-- =============================================================================
-- Perfil de hm.bronze.transactions  (fase 0.5, skill /perfil adaptada ao Databricks)
-- =============================================================================
-- Como rodar: no SQL Editor do Databricks, selecione UM bloco e clique em Run
-- (com texto selecionado, ele roda só a seleção). Me mande o resultado de cada bloco.
-- Tudo aqui só LÊ: nenhum bloco grava ou altera tabela.
-- Todas as colunas da bronze são texto (STRING); o tipo certo é descoberto medindo.
-- Modo ANSI: sempre try_cast (devolve NULL se não converter), nunca CAST em texto.
-- Privacidade: customer_id e article_id nunca aparecem individualmente; só contagens
-- e agregados.
-- Custo: a tabela tem ~31,8 milhões de linhas e o warehouse é 2X-Small. Rode um
-- bloco por vez e espere terminar. Os blocos 7 e 9 usam amostra de clientes.
--
-- O que é uma linha (hipótese a provar): UMA COMPRA de uma peça por um cliente
-- num dia, num canal, a um preço. Não existe coluna de quantidade: se o cliente
-- levou 2 unidades, a linha aparece repetida (bloco 2).
--
-- Convenções usadas nos blocos:
--   * Semana 0 = a última semana da base (16 a 22/09/2020, quarta a terça); as
--     semanas contam para trás a partir de 2020-09-22:
--       floor(datediff(DATE'2020-09-22', data) / 7)
--   * Preço = try_cast(price AS DOUBLE). Não usar DECIMAL: com 4 casas ele
--     destruiria a escala (os preços são frações minúsculas, ex.: 0.0508...).
--   * Amostra por cliente (decisão aprovada): o cliente entra se
--       pmod(xxhash64(concat(customer_id, ':', '<semente>')), 1000) < k
--     com k em milésimos (10 = 1%, 100 = 10%). O mesmo cliente tem todas as
--     suas compras na amostra ou nenhuma.
-- =============================================================================


-- 0. Inventário: já está no bloco 0 do articles.sql (cobre as 3 tabelas da bronze).


-- 1. Tamanho e conversões -------------------------------------------------------
-- Por quê: antes de qualquer análise, saber quantas linhas existem e se o texto
-- vira data e número. Se t_dat ou price não convertem em 100%, as linhas que
-- falham precisam de regra de limpeza. Datas mín/máx confirmam o período da base
-- (esperado até 2020-09-22) e os dias distintos mostram se há buracos.
SELECT count(*)                                                              AS linhas,
       round(100 * count_if(try_cast(t_dat AS DATE) IS NOT NULL) / count(*), 4) AS pct_t_dat_converte,
       min(try_cast(t_dat AS DATE))                                          AS data_min,
       max(try_cast(t_dat AS DATE))                                          AS data_max,
       count(DISTINCT try_cast(t_dat AS DATE))                               AS dias_distintos,
       round(100 * count_if(try_cast(price AS DOUBLE) IS NOT NULL) / count(*), 4) AS pct_price_converte,
       count_if(price IS NULL OR trim(price) = '')                           AS price_nulo_ou_vazio,
       count_if(customer_id IS NULL OR trim(customer_id) = '')               AS customer_id_nulo,    -- esperado 0
       count_if(article_id IS NULL OR trim(article_id) = '')                 AS article_id_nulo,     -- esperado 0
       min(length(customer_id))                                              AS menor_tamanho_customer_id,
       max(length(customer_id))                                              AS maior_tamanho_customer_id,
       min(length(article_id))                                               AS menor_tamanho_article_id,
       max(length(article_id))                                               AS maior_tamanho_article_id,
       count_if(_rescued_data IS NOT NULL)                                   AS linhas_com_dado_resgatado -- esperado 0: CSV lido sem sobras
FROM hm.bronze.transactions;


-- 1b. Canais de venda -----------------------------------------------------------
-- Por quê: sales_channel_id deve ter poucos valores (na H&M: 1 e 2, loja física e
-- online, mas o significado é hipótese: o dicionário do Kaggle não diz). Mostra
-- cada valor e quantas linhas tem, incluindo NULL e variações de escrita.
SELECT sales_channel_id,
       count(*)                                                       AS linhas,
       round(100 * count(*) / sum(count(*)) OVER (), 2)               AS pct
FROM hm.bronze.transactions
GROUP BY sales_channel_id
ORDER BY linhas DESC;


-- 2. Linhas repetidas -------------------------------------------------------------
-- Por quê: não há coluna de quantidade, então "levou 2 iguais" aparece como 2
-- linhas idênticas (mesmo dia, cliente, peça, preço e canal). Decisão já tomada:
-- na silver as repetidas viram uma linha com a coluna quantidade; aqui só medimos
-- o tamanho do fenômeno. Um "grupo" é um conjunto de linhas idênticas;
-- 'vezes' é quantas linhas o grupo tem (1x = linha única).
WITH grupos AS (
  SELECT count(*) AS vezes
  FROM hm.bronze.transactions
  GROUP BY t_dat, customer_id, article_id, price, sales_channel_id
)
SELECT sum(vezes)                                              AS linhas_totais,
       count(*)                                                AS linhas_distintas,
       round(100 * (sum(vezes) - count(*)) / sum(vezes), 2)    AS pct_linhas_repetidas, -- linhas que sobrariam após juntar
       count_if(vezes = 1)                                     AS grupos_1x,
       count_if(vezes = 2)                                     AS grupos_2x,
       count_if(vezes = 3)                                     AS grupos_3x,
       count_if(vezes BETWEEN 4 AND 5)                         AS grupos_4_a_5x,
       count_if(vezes >= 6)                                    AS grupos_6x_ou_mais,
       max(vezes)                                              AS maior_repeticao
FROM grupos;


-- 3. Cobertura no tempo por semana --------------------------------------------
-- Por quê: a avaliação usa semanas fechadas (semana 0 = 16 a 22/09/2020). Se
-- alguma semana tiver dias sem venda, a base tem buraco e o histórico dela não
-- é comparável. Esperado: 7 dias com venda em toda semana, talvez exceto a mais
-- antiga (semana cortada no início da base). Ordenado da semana 0 para trás.
SELECT floor(datediff(DATE'2020-09-22', d) / 7)  AS semana,   -- 0 = 16 a 22/09/2020
       min(d)                                    AS primeiro_dia,
       max(d)                                    AS ultimo_dia,
       count(*)                                  AS linhas,
       count(DISTINCT customer_id)               AS clientes_distintos,
       count(DISTINCT d)                         AS dias_com_venda
FROM (SELECT customer_id, try_cast(t_dat AS DATE) AS d FROM hm.bronze.transactions)
WHERE d IS NOT NULL
GROUP BY floor(datediff(DATE'2020-09-22', d) / 7)
ORDER BY semana;


-- 3b. Quantas semanas estão incompletas -------------------------------------------
-- Por quê: resume o bloco 3 em um número. Se só a semana mais antiga aparecer
-- com menos de 7 dias, é o corte do início da base e não é problema.
WITH semanas AS (
  SELECT floor(datediff(DATE'2020-09-22', d) / 7) AS semana,
         count(DISTINCT d)                        AS dias_com_venda
  FROM (SELECT try_cast(t_dat AS DATE) AS d FROM hm.bronze.transactions)
  WHERE d IS NOT NULL
  GROUP BY floor(datediff(DATE'2020-09-22', d) / 7)
)
SELECT count(*)                          AS semanas,
       count_if(dias_com_venda < 7)      AS semanas_com_menos_de_7_dias,
       max(semana)                       AS semana_mais_antiga,
       min(semana)                       AS semana_mais_recente   -- esperado 0
FROM semanas;


-- 4. Preço: distribuição ---------------------------------------------------------
-- Por quê: achar preço zero, negativo ou absurdo e ver se os canais têm escalas
-- diferentes. O preço do Kaggle está em escala transformada (não é moeda: o
-- significado fica para o relatório), então o que importa aqui é a forma:
-- mínimo, máximo e percentis. Uma linha por canal mais o TOTAL.
SELECT CASE WHEN grouping(sales_channel_id) = 1 THEN 'TOTAL' ELSE sales_channel_id END AS canal,
       count(*)                                     AS linhas,
       count(preco)                                 AS linhas_com_preco,
       min(preco)                                   AS preco_min,
       max(preco)                                   AS preco_max,
       percentile(preco, array(0.01, 0.05, 0.25, 0.5, 0.75, 0.95, 0.99)) AS percentis_1_5_25_50_75_95_99,
       count_if(preco = 0)                          AS zeros,
       count_if(preco < 0)                          AS negativos
FROM (SELECT sales_channel_id, try_cast(price AS DOUBLE) AS preco FROM hm.bronze.transactions)
GROUP BY ROLLUP (sales_channel_id)
ORDER BY grouping(sales_channel_id), sales_channel_id;


-- 5. Preço relativo (proxy de remarcação) ---------------------------------------
-- Por quê: não há coluna de preço cheio nem de desconto. Aproximação: preço da
-- linha ÷ maior preço já cobrado por aquela peça em toda a base. Se vier 0,7, a
-- peça foi vendida 30% abaixo do seu maior preço (provável promoção). É só um
-- proxy: peça que só existiu com desconto, ou que subiu de preço, engana.
-- Calcula o maior preço por peça uma vez (agregação prévia) e junta de volta.
WITH maximo AS (
  SELECT article_id, max(try_cast(price AS DOUBLE)) AS preco_max_peca
  FROM hm.bronze.transactions
  GROUP BY article_id
),
rel AS (
  SELECT try_cast(t.price AS DOUBLE) / m.preco_max_peca AS preco_relativo
  FROM hm.bronze.transactions t
  JOIN maximo m ON t.article_id = m.article_id
  WHERE m.preco_max_peca > 0
)
SELECT count(*)                                           AS linhas_avaliadas,
       count(preco_relativo)                              AS linhas_com_preco_relativo,
       min(preco_relativo)                                AS rel_min,
       max(preco_relativo)                                AS rel_max,   -- esperado 1
       percentile(preco_relativo, array(0.01, 0.05, 0.25, 0.5, 0.75, 0.95, 0.99)) AS percentis_1_5_25_50_75_95_99,
       round(100 * count_if(preco_relativo < 0.9) / count(preco_relativo), 2) AS pct_abaixo_de_0_9,
       round(100 * count_if(preco_relativo < 0.7) / count(preco_relativo), 2) AS pct_abaixo_de_0_7
FROM rel;


-- 6. Órfãos nos dois sentidos ----------------------------------------------------
-- Por quê: transação com cliente ou peça que não existe no cadastro quebra
-- joins (a linha some em INNER JOIN). E cliente/peça do cadastro sem nenhuma
-- venda não tem histórico: define quem é "cliente novo" e o que nunca vende.
-- 'linhas' = linhas de transação afetadas (ou itens do cadastro, nos dois
-- últimos casos); 'itens_distintos' = clientes ou peças envolvidos.
-- Esperado: 0 nas duas primeiras; as duas últimas são medida, não erro.
WITH tc AS (SELECT customer_id, count(*) AS n FROM hm.bronze.transactions GROUP BY customer_id),
     ta AS (SELECT article_id,  count(*) AS n FROM hm.bronze.transactions GROUP BY article_id)
SELECT 'transacoes sem cliente no cadastro' AS verificacao,
       coalesce(sum(n), 0) AS linhas, count(*) AS itens_distintos
FROM tc LEFT ANTI JOIN hm.bronze.customers c ON tc.customer_id = c.customer_id
UNION ALL
SELECT 'transacoes sem peca no cadastro',
       coalesce(sum(n), 0), count(*)
FROM ta LEFT ANTI JOIN hm.bronze.articles a ON ta.article_id = a.article_id
UNION ALL
SELECT 'clientes do cadastro sem nenhuma compra',
       count(*), count(DISTINCT c.customer_id)
FROM hm.bronze.customers c LEFT ANTI JOIN tc ON c.customer_id = tc.customer_id
UNION ALL
SELECT 'pecas do cadastro nunca vendidas',
       count(*), count(DISTINCT a.article_id)
FROM hm.bronze.articles a LEFT ANTI JOIN ta ON a.article_id = ta.article_id;


-- 7. Comportamento por cliente NA AMOSTRA (k = 100 = 10%, semente 's1') ----------
-- Por quê: mostra como o cliente compra, sem varrer a base inteira por cliente.
-- Dias distintos de compra e peças por cliente dizem o tamanho do histórico
-- disponível; "recompra" (mesma peça em 2 ou mais dias diferentes) mede o
-- potencial da fonte C2. Parâmetros nesta consulta: semente 's1' e k = 100.
WITH amostra AS (
  SELECT customer_id, t_dat, article_id
  FROM hm.bronze.transactions
  WHERE pmod(xxhash64(concat(customer_id, ':', 's1')), 1000) < 100   -- k = 100
),
por_cliente_peca AS (
  SELECT customer_id, article_id, count(DISTINCT t_dat) AS dias_da_peca
  FROM amostra
  GROUP BY customer_id, article_id
),
por_cliente AS (
  SELECT customer_id,
         count(*)                AS pecas_distintas,
         max(dias_da_peca)       AS max_dias_mesma_peca
  FROM por_cliente_peca
  GROUP BY customer_id
),
dias AS (
  SELECT customer_id, count(DISTINCT t_dat) AS dias_de_compra
  FROM amostra
  GROUP BY customer_id
)
SELECT count(*)                                                       AS clientes_na_amostra,
       percentile(d.dias_de_compra, array(0.01, 0.25, 0.5, 0.75, 0.9, 0.99)) AS dias_compra_p1_25_50_75_90_99,
       round(100 * count_if(d.dias_de_compra = 1) / count(*), 2)      AS pct_com_1_dia_so,
       round(100 * count_if(p.max_dias_mesma_peca >= 2) / count(*), 2) AS pct_com_recompra_mesma_peca,
       percentile(p.pecas_distintas, array(0.01, 0.25, 0.5, 0.75, 0.9, 0.99)) AS pecas_p1_25_50_75_90_99
FROM dias d
JOIN por_cliente p ON d.customer_id = p.customer_id;


-- 8. Peças novas por semana (base inteira, últimas 12 semanas) -------------------
-- Por quê: peça "nova" = primeira venda naquela semana. Se muitas vendas da
-- semana de teste vierem de peças sem histórico, as fontes baseadas em histórico
-- (C0 a C5) não alcançam essas vendas: é um teto para a cobertura. A semana da
-- primeira venda é a semana (0 = última) calculada como nos outros blocos.
-- 12 semanas = datas depois de 2020-06-30 (semana 11 começa em 2020-07-01).
WITH linhas AS (
  SELECT article_id, try_cast(t_dat AS DATE) AS d
  FROM hm.bronze.transactions
),
primeira AS (
  SELECT article_id,
         floor(datediff(DATE'2020-09-22', min(d)) / 7) AS semana_primeira_venda
  FROM linhas
  WHERE d IS NOT NULL
  GROUP BY article_id
),
novas AS (
  SELECT semana_primeira_venda AS semana, count(*) AS pecas_novas
  FROM primeira
  WHERE semana_primeira_venda <= 11
  GROUP BY semana_primeira_venda
),
vendas AS (
  SELECT floor(datediff(DATE'2020-09-22', l.d) / 7)                  AS semana,
         count(*)                                                    AS linhas_da_semana,
         count_if(floor(datediff(DATE'2020-09-22', l.d) / 7) = p.semana_primeira_venda) AS linhas_de_pecas_novas
  FROM linhas l
  JOIN primeira p ON l.article_id = p.article_id
  WHERE l.d > DATE'2020-06-30'   -- só as 12 últimas semanas (0 a 11)
  GROUP BY floor(datediff(DATE'2020-09-22', l.d) / 7)
)
SELECT v.semana,
       coalesce(n.pecas_novas, 0)                                    AS pecas_novas,
       v.linhas_da_semana,
       v.linhas_de_pecas_novas,
       round(100 * v.linhas_de_pecas_novas / v.linhas_da_semana, 2)  AS pct_vendas_de_pecas_novas
FROM vendas v
LEFT JOIN novas n ON v.semana = n.semana
ORDER BY v.semana;


-- 9. Estabilidade da amostra (critério aprovado) --------------------------------
-- Por quê: antes de usar amostra de clientes nas explorações, conferir se ela
-- representa a base: com k em (10, 20, 50, 100) milésimos e 3 sementes
-- ('s1','s2','s3'), as medidas devem ficar próximas entre sementes e entre k.
-- Se variarem muito, a amostra pequena não serve. Saída: 12 linhas.
-- Custo: o hash é calculado uma vez por (cliente, semente); só as transações dos
-- clientes que entram em alguma amostra (hash < 100) são lidas para agregar.
-- Clientes que estão em transactions mas não no cadastro contam como idade nula
-- (o bloco 6 mostra se existem). Recompra = mesma peça em 2 ou mais dias.
WITH sementes AS (
  SELECT col1 AS semente FROM VALUES ('s1'), ('s2'), ('s3')
),
ks AS (
  SELECT col1 AS k FROM VALUES (10), (20), (50), (100)
),
hashes AS (
  SELECT c.customer_id, s.semente,
         pmod(xxhash64(concat(c.customer_id, ':', s.semente)), 1000) AS h
  FROM (SELECT DISTINCT customer_id FROM hm.bronze.transactions) c
  CROSS JOIN sementes s
),
candidatos AS (
  SELECT customer_id, semente, h FROM hashes WHERE h < 100   -- maior k testado
),
pertence AS (   -- (k, semente, cliente): cliente entra na amostra de tamanho k
  SELECT ks.k, c.semente, c.customer_id
  FROM candidatos c
  JOIN ks ON c.h < ks.k
),
linhas AS (
  SELECT t.customer_id, t.t_dat, t.article_id, try_cast(t.price AS DOUBLE) AS preco
  FROM hm.bronze.transactions t
  WHERE t.customer_id IN (SELECT customer_id FROM candidatos)
),
por_cliente_peca AS (
  SELECT customer_id, article_id, count(*) AS n, count(DISTINCT t_dat) AS dias_da_peca
  FROM linhas
  GROUP BY customer_id, article_id
),
por_cliente AS (   -- medidas que não dependem de k nem da semente
  SELECT p.customer_id,
         sum(p.n)                                          AS linhas,
         max(p.dias_da_peca) >= 2                          AS tem_recompra,
         (try_cast(trim(max(c.age)) AS DOUBLE) IS NULL)    AS idade_nula
  FROM por_cliente_peca p
  LEFT JOIN hm.bronze.customers c ON p.customer_id = c.customer_id
  GROUP BY p.customer_id
),
medidas_cliente AS (
  SELECT pe.k, pe.semente,
         count(*)                                            AS clientes_na_amostra,
         round(avg(pc.linhas), 2)                            AS linhas_por_cliente_media,
         round(100 * avg(CASE WHEN pc.tem_recompra THEN 1 ELSE 0 END), 2) AS pct_clientes_com_recompra,
         round(100 * avg(CASE WHEN pc.idade_nula  THEN 1 ELSE 0 END), 2) AS pct_idade_nula
  FROM pertence pe
  JOIN por_cliente pc ON pe.customer_id = pc.customer_id
  GROUP BY pe.k, pe.semente
),
medidas_preco AS (
  SELECT pe.k, pe.semente,
         percentile(l.preco, 0.5) AS preco_mediana,
         percentile(l.preco, 0.9) AS preco_p90
  FROM linhas l
  JOIN pertence pe ON l.customer_id = pe.customer_id
  GROUP BY pe.k, pe.semente
)
SELECT m.k, m.semente,
       m.clientes_na_amostra,
       p.preco_mediana,
       p.preco_p90,
       m.linhas_por_cliente_media,
       m.pct_clientes_com_recompra,
       m.pct_idade_nula
FROM medidas_cliente m
JOIN medidas_preco p ON m.k = p.k AND m.semente = p.semente
ORDER BY m.k, m.semente;


-- 9b. Referência: as mesmas medidas na base inteira ------------------------------
-- Por quê: o critério aprovado (decisão nº 9) compara a amostra também com o valor
-- verdadeiro, não só as amostras entre si. Uma amostra pode ser estável e ainda
-- assim enviesada; contra a base inteira isso aparece. Clientes = quem comprou.
WITH por_cliente_peca AS (
  SELECT customer_id, article_id, count(*) AS n, count(DISTINCT t_dat) AS dias_da_peca
  FROM hm.bronze.transactions
  GROUP BY customer_id, article_id
),
por_cliente AS (
  SELECT p.customer_id, sum(p.n) AS linhas, max(p.dias_da_peca) >= 2 AS tem_recompra,
         (try_cast(trim(max(c.age)) AS DOUBLE) IS NULL) AS idade_nula
  FROM por_cliente_peca p
  LEFT JOIN hm.bronze.customers c ON p.customer_id = c.customer_id
  GROUP BY p.customer_id
)
SELECT 'base inteira'                                                    AS amostra,
       count(*)                                                          AS clientes,
       (SELECT percentile(try_cast(price AS DOUBLE), 0.5) FROM hm.bronze.transactions) AS preco_mediana,
       (SELECT percentile(try_cast(price AS DOUBLE), 0.9) FROM hm.bronze.transactions) AS preco_p90,
       round(avg(linhas), 2)                                             AS linhas_por_cliente_media,
       round(100 * avg(CASE WHEN tem_recompra THEN 1 ELSE 0 END), 2)     AS pct_clientes_com_recompra,
       round(100 * avg(CASE WHEN idade_nula THEN 1 ELSE 0 END), 2)       AS pct_idade_nula
FROM por_cliente;


-- Nota final: o significado do preço (escala transformada, não é moeda) será
-- discutido no relatório do perfil; aqui só medimos a forma da distribuição.
