-- =====================================================================
-- Silver · conferência por outro caminho (skill /limpeza, passo 7). Só lê.
-- Direto da bronze, com conversão própria, sem reaproveitar a passagem
-- nem o SQL da limpeza. Rodar depois do passo 3 das três tabelas.
-- =====================================================================

-- 1. bruto = limpo + rejeitado (cadastros, em linhas)
SELECT 'articles' AS tabela,
       (SELECT count(*) FROM hm.bronze.articles)          AS bruto,
       (SELECT count(*) FROM hm.silver.articles)          AS limpo,
       (SELECT count(*) FROM hm.silver.articles_rejected) AS rejeitado
UNION ALL
SELECT 'customers',
       (SELECT count(*) FROM hm.bronze.customers),
       (SELECT count(*) FROM hm.silver.customers),
       (SELECT count(*) FROM hm.silver.customers_rejected);

-- 2. transactions por semana: unidades e valor (preço × 59.000, somado em DECIMAL)
--    bronze (cada linha = 1 unidade) contra silver (soma de quantidade) + rejeitados.
--    Esperado: diferenca_unidades = 0 e diferenca_valor = 0 em todas as 105 semanas.
WITH bronze AS (
  SELECT floor(datediff(DATE'2020-09-22', to_date(t_dat)) / 7) AS semana,
         count(*) AS unidades,
         sum(CAST(round(CAST(price AS DECIMAL(20,12)) * 59000) AS DECIMAL(20,0))) AS valor_x59000
  FROM hm.bronze.transactions
  GROUP BY 1
),
silver AS (
  SELECT floor(datediff(DATE'2020-09-22', t_dat) / 7) AS semana,
         sum(quantidade) AS unidades,
         sum(CAST(preco_x59000 AS DECIMAL(20,0)) * quantidade) AS valor_x59000
  FROM hm.silver.transactions
  GROUP BY 1
),
rejeitado AS (
  SELECT floor(datediff(DATE'2020-09-22', try_cast(t_dat AS DATE)) / 7) AS semana,
         count(*) AS unidades,
         sum(CAST(round(try_cast(price AS DECIMAL(20,12)) * 59000) AS DECIMAL(20,0))) AS valor_x59000
  FROM hm.silver.transactions_rejected
  GROUP BY 1
)
SELECT count(*)                                                                   AS semanas,
       sum(b.unidades)                                                            AS unidades_bronze,
       sum(s.unidades)                                                            AS unidades_silver,
       sum(coalesce(r.unidades, 0))                                               AS unidades_rejeitadas,
       count_if(b.unidades <> coalesce(s.unidades, 0) + coalesce(r.unidades, 0))  AS semanas_com_diferenca_unidades,
       count_if(b.valor_x59000 <> coalesce(s.valor_x59000, 0) + coalesce(r.valor_x59000, 0)) AS semanas_com_diferenca_valor,
       sum(b.valor_x59000)                                                        AS valor_bronze_x59000,
       sum(s.valor_x59000)                                                        AS valor_silver_x59000
FROM bronze b
LEFT JOIN silver s    ON b.semana = s.semana
LEFT JOIN rejeitado r ON b.semana = r.semana;

-- 3. linhas por regra da limpeza contra o perfil (docs/perfil_hm.md)
SELECT count_if(product_type_name = 'desconhecido')          AS desconhecido_tipo,            -- perfil: 121
       count_if(product_group_name = 'desconhecido')         AS desconhecido_grupo_produto,   -- 121
       count_if(graphical_appearance_name = 'desconhecido')  AS desconhecido_estampa,         -- 52
       count_if(colour_group_name = 'desconhecido')          AS desconhecido_cor,             -- 28
       count_if(perceived_colour_value_name = 'desconhecido')  AS desconhecido_tom,           -- 28
       count_if(perceived_colour_master_name = 'desconhecido') AS desconhecido_familia_cor,   -- 685
       count_if(colour_group_name = 'indefinido')            AS indefinido_cor,               -- 105
       count_if(perceived_colour_value_name = 'indefinido')  AS indefinido_tom,               -- 105
       count_if(perceived_colour_master_name = 'indefinido') AS indefinido_familia_cor,       -- 105
       count(DISTINCT department_no)                         AS departamentos,                -- 299
       count(DISTINCT departamento_rotulo)                   AS rotulos_departamento          -- conferir: deve ficar perto de 299
FROM hm.silver.articles;

SELECT count_if(fn)                     AS fn_verdadeiro,          -- 476.930
       count_if(active)                 AS active_verdadeiro,      -- 464.404
       count_if(NOT idade_informada)    AS idade_vazia,            -- 15.861
       count_if(cep_suspeito)           AS cep_suspeito,           -- 120.303
       count_if(fashion_news_frequency = 'None') AS none_restante, -- 0
       min(age) AS idade_min, max(age) AS idade_max                -- 16 e 99
FROM hm.silver.customers;

SELECT count(*)                        AS linhas,                  -- 28.813.419
       sum(quantidade)                 AS unidades,                -- 31.788.324
       count_if(quantidade_atipica)    AS quantidade_atipica,      -- 16.927
       max(quantidade)                 AS maior_quantidade,        -- 569
       min(preco_relativo)             AS preco_relativo_min,
       max(preco_relativo)             AS preco_relativo_max,      -- 1
       count_if(preco_relativo IS NULL) AS preco_relativo_nulo     -- 0
FROM hm.silver.transactions;

-- 4. órfãos entre as tabelas da silver (perfil: 0 e 0)
SELECT (SELECT count(*) FROM hm.silver.transactions t LEFT ANTI JOIN hm.silver.customers c ON t.customer_id = c.customer_id) AS sem_cliente,
       (SELECT count(*) FROM hm.silver.transactions t LEFT ANTI JOIN hm.silver.articles  a ON t.article_id  = a.article_id)  AS sem_peca;

-- 5. impressão digital para a idempotência (rodar antes e depois de refazer os passos 1 a 3; tem de dar igual)
SELECT 'articles' AS tabela, count(*) AS linhas,
       sum(CAST(xxhash64(* EXCEPT (_processado_em)) AS DECIMAL(38,0))) AS hash_soma
FROM hm.silver.articles
UNION ALL
SELECT 'customers', count(*), sum(CAST(xxhash64(* EXCEPT (_processado_em)) AS DECIMAL(38,0))) FROM hm.silver.customers
UNION ALL
SELECT 'transactions', count(*), sum(CAST(xxhash64(* EXCEPT (_processado_em)) AS DECIMAL(38,0))) FROM hm.silver.transactions;
