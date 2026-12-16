-- =============================================================================
-- Perfil de hm.bronze.customers  (fase 0.5, skill /perfil adaptada ao Databricks)
-- =============================================================================
-- Como rodar: no SQL Editor do Databricks, selecione UM bloco e clique em Run
-- (com texto selecionado, ele roda só a seleção). Me mande o resultado de cada bloco.
-- Tudo aqui só LÊ: nenhum bloco grava ou altera tabela.
-- Todas as colunas da bronze são texto (STRING); o tipo certo é descoberto medindo.
-- Privacidade: customer_id e postal_code são hashes de pessoas. Nenhum bloco
-- mostra esses valores; só contagens e agregados.
--
-- O que é uma linha (hipótese a provar no bloco 1): UM CLIENTE (customer_id).
-- =============================================================================


-- 0. Inventário: já está no bloco 0 do articles.sql (cobre as 3 tabelas da bronze).


-- 1. Tamanho e prova da chave ---------------------------------------------------
-- Por quê: se customer_id for a chave, linhas = distintos e nenhum nulo.
-- O comprimento mín/máx confere que todos os hashes têm o mesmo tamanho
-- (tamanho diferente indicaria texto cortado ou lixo).
SELECT count(*)                                         AS linhas,
       count(DISTINCT customer_id)                      AS customer_id_distintos,
       count(*) - count(DISTINCT customer_id)           AS diferenca,           -- esperado 0
       count_if(customer_id IS NULL OR trim(customer_id) = '') AS customer_id_nulo, -- esperado 0
       min(length(customer_id))                         AS menor_tamanho_id,
       max(length(customer_id))                         AS maior_tamanho_id,
       count_if(_rescued_data IS NOT NULL)              AS linhas_com_dado_resgatado -- esperado 0: CSV lido sem sobras
FROM hm.bronze.customers;


-- 2. Duplicatas exatas -----------------------------------------------------------
-- Por quê: duas linhas idênticas (fora as colunas de controle) inflariam
-- contagens e joins. Esperado 0 se a chave do bloco 1 se confirmar.
SELECT count(*) AS linhas,
       (SELECT count(*) FROM (
          SELECT DISTINCT * EXCEPT (_arquivo_origem, _carregado_em)
          FROM hm.bronze.customers)) AS linhas_distintas
FROM hm.bronze.customers;


-- 3. Perfil automático por coluna ---------------------------------------------
-- Por quê: uma visão de todas as colunas de uma vez: nulos, vazios, distintos,
-- menor e maior valor, % que vira número inteiro e o tamanho do texto.
-- UNPIVOT transforma as 7 colunas de dados em linhas (coluna, valor) para medir
-- tudo numa consulta só. Atenção: min/max aqui são de TEXTO (ordem alfabética);
-- o mínimo/máximo numérico sai de min_num/max_num. Para customer_id e
-- postal_code, min_texto/max_texto mostrariam hashes: por isso ficam de fora
-- (aqui só entram contagens e tamanhos).
WITH longo AS (
  SELECT coluna, valor
  FROM hm.bronze.customers
  UNPIVOT INCLUDE NULLS (valor FOR coluna IN (
    customer_id, FN, Active, club_member_status, fashion_news_frequency,
    age, postal_code))
)
SELECT coluna,
       count_if(valor IS NULL)                                   AS nulos,
       count_if(valor IS NOT NULL AND trim(valor) = '')          AS vazios,
       count(DISTINCT valor)                                     AS distintos,
       CASE WHEN coluna IN ('customer_id', 'postal_code') THEN NULL ELSE min(valor) END AS min_texto,
       CASE WHEN coluna IN ('customer_id', 'postal_code') THEN NULL ELSE max(valor) END AS max_texto,
       round(100 * count_if(try_cast(valor AS BIGINT) IS NOT NULL) / count(*), 1) AS pct_converte_inteiro,
       min(try_cast(valor AS BIGINT))                            AS min_num,
       max(try_cast(valor AS BIGINT))                            AS max_num,
       count_if(try_cast(valor AS BIGINT) < 0)                   AS negativos,
       min(length(valor))                                        AS menor_tamanho,
       max(length(valor))                                        AS maior_tamanho
FROM longo
GROUP BY coluna
ORDER BY coluna;


-- 4. Valores de cada coluna categórica ------------------------------------------
-- Por quê: ver todos os valores existentes e quantas vezes aparecem, incluindo
-- NULL e variações de escrita ('NONE' vs 'None', 'ACTIVE' vs 'Active').
-- Cada variação precisa virar uma só categoria na silver. Hipótese a testar
-- (não afirmar sem prova): em FN e Active, NULL pode significar "não" em vez de
-- "não sabemos". Se a coluna só tiver um valor preenchido e NULL, vira pergunta.
WITH longo AS (
  SELECT coluna, valor
  FROM hm.bronze.customers
  UNPIVOT INCLUDE NULLS (valor FOR coluna IN (
    FN, Active, club_member_status, fashion_news_frequency))
)
SELECT coluna, valor, count(*) AS clientes,
       round(100 * count(*) / sum(count(*)) OVER (PARTITION BY coluna), 2) AS pct
FROM longo
GROUP BY coluna, valor
ORDER BY coluna, clientes DESC;


-- 5. Idade -----------------------------------------------------------------------
-- Por quê: a idade vira a faixa etária da fonte C1 (populares por faixa) e do
-- painel. Mede quanto falta, se algum texto não vira número, e como se
-- distribui (percentis e faixas) para achar idades impossíveis (ex.: < 16 ou > 90).
-- Converte para DOUBLE (e não INT): se o CSV trouxer "49.0", INT viraria nulo
-- e a idade pareceria faltante. Idade com casa decimal é contada à parte.
WITH c AS (
  SELECT age, try_cast(trim(age) AS DOUBLE) AS idade FROM hm.bronze.customers
)
SELECT count(*)                                                        AS clientes,
       round(100 * count_if(age IS NULL OR trim(age) = '') / count(*), 2) AS pct_nula,
       round(100 * count_if(age IS NOT NULL AND trim(age) <> '' AND idade IS NULL) / count(*), 2) AS pct_nao_converte,
       count_if(idade <> floor(idade))                                 AS idade_nao_inteira,   -- esperado 0
       min(idade)                                                      AS idade_min,
       max(idade)                                                      AS idade_max,
       percentile(idade, array(0.01, 0.05, 0.25, 0.5, 0.75, 0.95, 0.99)) AS percentis_1_5_25_50_75_95_99,
       count_if(idade < 16)                                            AS faixa_menor_16,
       count_if(idade >= 16 AND idade < 25)                            AS faixa_16_24,
       count_if(idade >= 25 AND idade < 35)                            AS faixa_25_34,
       count_if(idade >= 35 AND idade < 45)                            AS faixa_35_44,
       count_if(idade >= 45 AND idade < 55)                            AS faixa_45_54,
       count_if(idade >= 55 AND idade < 65)                            AS faixa_55_64,
       count_if(idade >= 65)                                           AS faixa_65_mais,
       count_if(idade IS NULL)                                         AS faixa_nula
FROM c;


-- 6. A idade faltante é aleatória? -----------------------------------------------
-- Por quê: se a % de idade nula for parecida em todos os grupos, o faltante é
-- "aleatório" e dá para ignorar. Se variar muito entre grupos (ex.: quem não
-- assina a newsletter tem muito mais idade nula), o faltante é informativo:
-- preencher com a média esconderia isso. Por isso a silver vai marcar o
-- faltante como faixa própria, sem preencher. 'clientes' mostra o tamanho de
-- cada grupo (grupo pequeno tem % instável).
WITH base AS (
  SELECT club_member_status, fashion_news_frequency, FN, Active,
         (try_cast(trim(age) AS DOUBLE) IS NULL) AS idade_nula
  FROM hm.bronze.customers
),
longo AS (
  SELECT 'club_member_status' AS grupo, club_member_status AS valor, idade_nula FROM base UNION ALL
  SELECT 'fashion_news_frequency',      fashion_news_frequency,      idade_nula FROM base UNION ALL
  SELECT 'FN',                          FN,                          idade_nula FROM base UNION ALL
  SELECT 'Active',                      Active,                      idade_nula FROM base
)
SELECT grupo, valor,
       count(*)                                         AS clientes,
       count_if(idade_nula)                             AS idade_nula,
       round(100 * count_if(idade_nula) / count(*), 2)  AS pct_idade_nula
FROM longo
GROUP BY grupo, valor
ORDER BY grupo, clientes DESC;


-- 7. postal_code: concentração (sem mostrar nenhum código) ------------------------
-- Por quê: o postal_code é um hash, não dá para ler. O que dá para medir é se
-- há um "código-curinga" usado no lugar do vazio: um só código com milhares de
-- clientes é suspeito. Mostra quantos códigos têm 1 cliente, 2-10, 11-100 e
-- mais de 100, e o tamanho do maior grupo. Nunca lista o valor do código.
WITH por_codigo AS (
  SELECT postal_code, count(*) AS clientes
  FROM hm.bronze.customers
  WHERE postal_code IS NOT NULL AND trim(postal_code) <> ''
  GROUP BY postal_code
)
SELECT count(*)                                  AS codigos_distintos,
       count_if(clientes = 1)                    AS codigos_com_1_cliente,
       count_if(clientes BETWEEN 2 AND 10)       AS codigos_com_2_a_10,
       count_if(clientes BETWEEN 11 AND 100)     AS codigos_com_11_a_100,
       count_if(clientes > 100)                  AS codigos_com_mais_de_100,
       max(clientes)                             AS maior_numero_de_clientes_num_codigo,
       (SELECT count_if(postal_code IS NULL OR trim(postal_code) = '')
          FROM hm.bronze.customers)              AS clientes_sem_codigo
FROM por_codigo;


-- Órfãos (cliente sem compra / compra sem cliente) ficam no transactions.sql,
-- porque dependem da tabela grande.
