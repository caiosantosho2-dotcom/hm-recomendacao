-- =============================================================================
-- Perfil de hm.bronze.articles  (fase 0.5, skill /perfil adaptada ao Databricks)
-- =============================================================================
-- Como rodar: no SQL Editor do Databricks, selecione UM bloco e clique em Run
-- (com texto selecionado, ele roda só a seleção). Me mande o resultado de cada bloco.
-- Tudo aqui só LÊ: nenhum bloco grava ou altera tabela.
-- Todas as colunas da bronze são texto (STRING); o tipo certo é descoberto medindo.
--
-- O que é uma linha (hipótese a provar no bloco 1): UMA PEÇA À VENDA, ou seja,
-- um modelo numa cor específica (article_id). Várias cores do mesmo modelo
-- compartilham o product_code.
-- =============================================================================


-- 0. Inventário: colunas e tipos das 3 tabelas da bronze, numa consulta só --------
-- Por quê: confirmar os nomes das colunas antes de usá-los nos outros blocos
-- e ver se o read_files criou a coluna _rescued_data (linhas que não couberam
-- no esquema). Uma consulta no information_schema serve as 3 tabelas de uma vez
-- (ideia da skill ecm-schema-mapping da Databricks): lê só nomes e tipos, nenhuma linha.
-- Esperado em articles: 25 colunas de dados + _arquivo_origem + _carregado_em,
-- todas STRING (fora _carregado_em, que é TIMESTAMP).
SELECT table_name, ordinal_position, column_name, data_type
FROM hm.information_schema.columns
WHERE table_schema = 'bronze'
ORDER BY table_name, ordinal_position;


-- 1. Tamanho e prova da chave ---------------------------------------------------
-- Por quê: se article_id for a chave, linhas = distintos e nenhum nulo.
-- Também confere o formato: 10 dígitos, com o zero à esquerda preservado
-- (foi por isso que a bronze ficou toda como texto, decisão nº 2).
SELECT count(*)                                         AS linhas,
       count(DISTINCT article_id)                       AS article_id_distintos,
       count(*) - count(DISTINCT article_id)            AS diferenca,          -- esperado 0
       count_if(article_id IS NULL OR trim(article_id) = '') AS article_id_nulo, -- esperado 0
       count_if(article_id NOT RLIKE '^[0-9]{10}$')     AS fora_do_formato_10_digitos,
       count_if(article_id LIKE '0%')                   AS comecam_com_zero,
       count(DISTINCT product_code)                     AS product_code_distintos,
       count_if(_rescued_data IS NOT NULL)              AS linhas_com_dado_resgatado -- esperado 0: CSV lido sem sobras
FROM hm.bronze.articles;


-- 2. Duplicatas exatas -----------------------------------------------------------
-- Por quê: duas linhas idênticas (fora as colunas de controle) inflariam
-- contagens e joins. Esperado 0 se a chave do bloco 1 se confirmar.
SELECT count(*) AS linhas,
       (SELECT count(*) FROM (
          SELECT DISTINCT * EXCEPT (_arquivo_origem, _carregado_em)
          FROM hm.bronze.articles)) AS linhas_distintas
FROM hm.bronze.articles;


-- 3. Perfil automático por coluna ---------------------------------------------
-- Por quê: uma visão de todas as colunas de uma vez: nulos, vazios, distintos,
-- menor e maior valor, % que vira número inteiro e o tamanho do texto.
-- UNPIVOT transforma as 25 colunas em linhas (coluna, valor) para medir tudo
-- numa consulta só. Atenção: min/max aqui são de TEXTO (ordem alfabética:
-- '10' vem antes de '9'); o mínimo/máximo numérico sai das colunas min_num/max_num.
WITH longo AS (
  SELECT coluna, valor
  FROM hm.bronze.articles
  UNPIVOT INCLUDE NULLS (valor FOR coluna IN (
    article_id, product_code, prod_name, product_type_no, product_type_name,
    product_group_name, graphical_appearance_no, graphical_appearance_name,
    colour_group_code, colour_group_name, perceived_colour_value_id,
    perceived_colour_value_name, perceived_colour_master_id,
    perceived_colour_master_name, department_no, department_name, index_code,
    index_name, index_group_no, index_group_name, section_no, section_name,
    garment_group_no, garment_group_name, detail_desc))
)
SELECT coluna,
       count_if(valor IS NULL)                                   AS nulos,
       count_if(valor IS NOT NULL AND trim(valor) = '')          AS vazios,
       count(DISTINCT valor)                                     AS distintos,
       min(valor)                                                AS min_texto,
       max(valor)                                                AS max_texto,
       round(100 * count_if(try_cast(valor AS BIGINT) IS NOT NULL) / count(*), 1) AS pct_converte_inteiro,
       min(try_cast(valor AS BIGINT))                            AS min_num,
       max(try_cast(valor AS BIGINT))                            AS max_num,
       count_if(try_cast(valor AS BIGINT) < 0)                   AS negativos,
       min(length(valor))                                        AS menor_tamanho,
       max(length(valor))                                        AS maior_tamanho
FROM longo
GROUP BY coluna
ORDER BY coluna;


-- 4. Textos de "sem informação" -------------------------------------------------
-- Por quê: bases de varejo costumam dizer "não sei" de vários jeitos
-- ('Unknown', 'Undefined', '-1', vazio...). Cada jeito precisa virar regra
-- na silver, senão aparece como uma categoria "de verdade" no painel.
WITH longo AS (
  SELECT coluna, valor
  FROM hm.bronze.articles
  UNPIVOT INCLUDE NULLS (valor FOR coluna IN (
    product_code, prod_name, product_type_no, product_type_name,
    product_group_name, graphical_appearance_no, graphical_appearance_name,
    colour_group_code, colour_group_name, perceived_colour_value_id,
    perceived_colour_value_name, perceived_colour_master_id,
    perceived_colour_master_name, department_no, department_name, index_code,
    index_name, index_group_no, index_group_name, section_no, section_name,
    garment_group_no, garment_group_name, detail_desc))
)
SELECT coluna, valor, count(*) AS linhas
FROM longo
WHERE valor IS NULL
   OR trim(valor) = ''
   OR upper(trim(valor)) IN ('UNKNOWN', 'UNDEFINED', 'NONE', 'N/A', 'NA', '-', '-1', 'NULL', 'OTHER')
   OR try_cast(valor AS BIGINT) < 0
GROUP BY coluna, valor
ORDER BY coluna, linhas DESC;


-- 5. Código e nome andam juntos? -------------------------------------------------
-- Por quê: cada par (código, nome) deveria ser 1 para 1. Se um código tem dois
-- nomes, o painel mostra a mesma coisa com dois rótulos; se um nome tem dois
-- códigos, somar pelo nome junta coisas diferentes. Isso decide se a silver
-- agrupa pelo código ou pelo nome.
WITH pares AS (
  SELECT 'product_type'         AS par, product_type_no         AS codigo, product_type_name         AS nome FROM hm.bronze.articles UNION ALL
  SELECT 'graphical_appearance',        graphical_appearance_no,          graphical_appearance_name         FROM hm.bronze.articles UNION ALL
  SELECT 'colour_group',                colour_group_code,                colour_group_name                 FROM hm.bronze.articles UNION ALL
  SELECT 'perceived_colour_value',      perceived_colour_value_id,        perceived_colour_value_name       FROM hm.bronze.articles UNION ALL
  SELECT 'perceived_colour_master',     perceived_colour_master_id,       perceived_colour_master_name      FROM hm.bronze.articles UNION ALL
  SELECT 'department',                  department_no,                    department_name                   FROM hm.bronze.articles UNION ALL
  SELECT 'index',                       index_code,                       index_name                        FROM hm.bronze.articles UNION ALL
  SELECT 'index_group',                 index_group_no,                   index_group_name                  FROM hm.bronze.articles UNION ALL
  SELECT 'section',                     section_no,                       section_name                      FROM hm.bronze.articles UNION ALL
  SELECT 'garment_group',               garment_group_no,                 garment_group_name                FROM hm.bronze.articles
),
por_codigo AS (SELECT par, codigo, count(DISTINCT nome) AS n FROM pares GROUP BY par, codigo),
por_nome   AS (SELECT par, nome,   count(DISTINCT codigo) AS n FROM pares GROUP BY par, nome)
SELECT c.par,
       c.codigos,
       c.codigos_com_mais_de_um_nome,
       n.nomes,
       n.nomes_com_mais_de_um_codigo
FROM (SELECT par, count(*) AS codigos, count_if(n > 1) AS codigos_com_mais_de_um_nome FROM por_codigo GROUP BY par) c
JOIN (SELECT par, count(*) AS nomes,   count_if(n > 1) AS nomes_com_mais_de_um_codigo FROM por_nome   GROUP BY par) n
  USING (par)
ORDER BY c.par;


-- 5b. Exemplos dos nomes com mais de um código ----------------------------------
-- Rode só se o bloco 5 mostrar nomes_com_mais_de_um_codigo > 0 em department ou
-- section (os casos mais prováveis). Serve para entender, não para decidir.
SELECT department_name, count(DISTINCT department_no) AS codigos,
       collect_set(section_name) AS secoes
FROM hm.bronze.articles
GROUP BY department_name
HAVING count(DISTINCT department_no) > 1
ORDER BY codigos DESC
LIMIT 20;


-- 6. A hierarquia encaixa? -------------------------------------------------------
-- Por quê: o painel quebra a venda por grupo > departamento > tipo. Se um
-- departamento aparece em mais de uma seção, ou um tipo em mais de um grupo,
-- a árvore não é uma árvore e o "drill-down" do painel soma errado.
SELECT 'department -> section'         AS relacao, count_if(n > 1) AS filhos_com_mais_de_um_pai, count(*) AS filhos
FROM (SELECT department_no, count(DISTINCT section_no) AS n FROM hm.bronze.articles GROUP BY department_no)
UNION ALL
SELECT 'department -> index_group',     count_if(n > 1), count(*)
FROM (SELECT department_no, count(DISTINCT index_group_no) AS n FROM hm.bronze.articles GROUP BY department_no)
UNION ALL
SELECT 'department -> garment_group',   count_if(n > 1), count(*)
FROM (SELECT department_no, count(DISTINCT garment_group_no) AS n FROM hm.bronze.articles GROUP BY department_no)
UNION ALL
SELECT 'section -> index_group',        count_if(n > 1), count(*)
FROM (SELECT section_no, count(DISTINCT index_group_no) AS n FROM hm.bronze.articles GROUP BY section_no)
UNION ALL
SELECT 'index -> index_group',          count_if(n > 1), count(*)
FROM (SELECT index_code, count(DISTINCT index_group_no) AS n FROM hm.bronze.articles GROUP BY index_code)
UNION ALL
SELECT 'product_type -> product_group', count_if(n > 1), count(*)
FROM (SELECT product_type_no, count(DISTINCT product_group_name) AS n FROM hm.bronze.articles GROUP BY product_type_no)
UNION ALL
SELECT 'product_code -> product_type',  count_if(n > 1), count(*)
FROM (SELECT product_code, count(DISTINCT product_type_no) AS n FROM hm.bronze.articles GROUP BY product_code);


-- 7. Modelo (product_code) e suas cores ------------------------------------------
-- Por quê: a fonte C3 da recomendação ("outra cor da mesma peça") só funciona
-- se os modelos tiverem várias variações. Também confere se o article_id
-- começa com o product_code (padrão da H&M: 7 dígitos do modelo + 3 da variação).
WITH por_modelo AS (
  SELECT product_code,
         count(*)                          AS variacoes,
         count(DISTINCT colour_group_code) AS cores
  FROM hm.bronze.articles
  GROUP BY product_code
)
SELECT count(*)                                AS modelos,
       count_if(variacoes = 1)                 AS modelos_com_1_variacao,
       round(100 * count_if(variacoes > 1) / count(*), 1) AS pct_modelos_com_mais_de_1,
       percentile(variacoes, 0.5)              AS mediana_variacoes,
       max(variacoes)                          AS max_variacoes,
       count_if(cores < variacoes)             AS modelos_com_variacao_de_mesma_cor,
       (SELECT count_if(substr(article_id, 1, 7) <> lpad(product_code, 7, '0'))
          FROM hm.bronze.articles)             AS article_id_nao_comeca_com_product_code -- esperado 0
FROM por_modelo;


-- Órfãos (peça nunca vendida / venda de peça sem cadastro) ficam no
-- transactions.sql, porque dependem da tabela grande.
