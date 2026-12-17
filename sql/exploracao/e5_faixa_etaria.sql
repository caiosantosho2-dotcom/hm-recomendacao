-- E5 · C1 (mais vendidas na faixa etária do cliente) contra C0, no mesmo K.
-- Dois jogos de cortes (config/exploracao.yaml: faixas_idade A e B); popularidade da última semana (L = 1),
-- base inteira. Cliente sem idade recebe a lista geral (C0). Só lê.
WITH params AS (
  SELECT DATE'2020-09-22' AS data_fim, 6 AS ref_min, 13 AS ref_max, 's1' AS semente, 100 AS milesimos
),
clientes AS (
  SELECT customer_id,
         CASE WHEN age IS NULL THEN 'geral' WHEN age < 25 THEN 'A1' WHEN age < 35 THEN 'A2'
              WHEN age < 45 THEN 'A3' WHEN age < 55 THEN 'A4' ELSE 'A5' END AS faixa_a,
         CASE WHEN age IS NULL THEN 'geral' WHEN age < 22 THEN 'B1' WHEN age < 26 THEN 'B2'
              WHEN age < 31 THEN 'B3' WHEN age < 41 THEN 'B4' WHEN age < 51 THEN 'B5' ELSE 'B6' END AS faixa_b
  FROM hm.silver.customers
),
base AS (
  SELECT t.customer_id, t.article_id, t.quantidade, c.faixa_a, c.faixa_b,
         CAST(floor(datediff(p.data_fim, t.t_dat) / 7) AS INT) AS semana
  FROM hm.silver.transactions t
  JOIN clientes c ON c.customer_id = t.customer_id
  CROSS JOIN params p
),
-- popularidade: por faixa de cada jogo e geral, semana anterior a w
venda AS (
  SELECT semana, 'A' AS jogo, faixa_a AS faixa, article_id, quantidade FROM base WHERE faixa_a <> 'geral'
  UNION ALL
  SELECT semana, 'B', faixa_b, article_id, quantidade FROM base WHERE faixa_b <> 'geral'
  UNION ALL
  SELECT semana, 'A', 'geral', article_id, quantidade FROM base
  UNION ALL
  SELECT semana, 'B', 'geral', article_id, quantidade FROM base
),
refs AS (
  SELECT explode(sequence(p.ref_min, p.ref_max)) AS w FROM params p
),
popularidade AS (
  SELECT r.w, v.jogo, v.faixa, v.article_id,
         row_number() OVER (PARTITION BY r.w, v.jogo, v.faixa ORDER BY sum(v.quantidade) DESC, v.article_id) AS posicao
  FROM refs r JOIN venda v ON v.semana = r.w + 1
  GROUP BY r.w, v.jogo, v.faixa, v.article_id
),
alvo AS (
  SELECT DISTINCT b.customer_id, b.article_id, b.semana AS w, b.faixa_a, b.faixa_b
  FROM base b CROSS JOIN params p
  WHERE b.semana BETWEEN p.ref_min AND p.ref_max
    AND pmod(xxhash64(concat(b.customer_id, ':', p.semente)), 1000) < p.milesimos
),
cobertura AS (
  SELECT a.w, k.k,
         100 * avg(CASE WHEN g.posicao  <= k.k THEN 1 ELSE 0 END) AS cob_c0,
         100 * avg(CASE WHEN pa.posicao <= k.k THEN 1 ELSE 0 END) AS cob_c1_a,
         100 * avg(CASE WHEN pb.posicao <= k.k THEN 1 ELSE 0 END) AS cob_c1_b
  FROM alvo a
  CROSS JOIN (SELECT explode(array(12, 50, 100, 200)) AS k) k
  LEFT JOIN popularidade g  ON g.w  = a.w AND g.jogo  = 'A' AND g.faixa  = 'geral'   AND g.article_id  = a.article_id
  LEFT JOIN popularidade pa ON pa.w = a.w AND pa.jogo = 'A' AND pa.faixa = a.faixa_a AND pa.article_id = a.article_id
  LEFT JOIN popularidade pb ON pb.w = a.w AND pb.jogo = 'B' AND pb.faixa = a.faixa_b AND pb.article_id = a.article_id
  GROUP BY a.w, k.k
)
SELECT k,
       round(avg(cob_c0), 2) AS c0_media,
       round(avg(cob_c1_a), 2) AS c1_a_media,
       round(avg(cob_c1_b), 2) AS c1_b_media,
       round(min(cob_c1_a - cob_c0), 2) AS ganho_a_min, round(max(cob_c1_a - cob_c0), 2) AS ganho_a_max,
       round(min(cob_c1_b - cob_c0), 2) AS ganho_b_min, round(max(cob_c1_b - cob_c0), 2) AS ganho_b_max
FROM cobertura
GROUP BY k
ORDER BY k;

-- Bloco 2 · Prova: ganho da C1 (jogo A) sobre a C0, K = 12 e K = 50, 8 semanas juntas.
-- IC 95% por bootstrap de Poisson por cliente (200 réplicas, peso por hash com semente 'b').
-- Duas comparações: correção de Holm lida pelo limite inferior (ver docs/exploracao_hm.md).
WITH params AS (
  SELECT DATE'2020-09-22' AS data_fim, 6 AS ref_min, 13 AS ref_max, 's1' AS semente, 100 AS milesimos, 200 AS replicas
),
clientes AS (
  SELECT customer_id,
         CASE WHEN age IS NULL THEN 'geral' WHEN age < 25 THEN 'A1' WHEN age < 35 THEN 'A2'
              WHEN age < 45 THEN 'A3' WHEN age < 55 THEN 'A4' ELSE 'A5' END AS faixa
  FROM hm.silver.customers
),
base AS (
  SELECT t.customer_id, t.article_id, t.quantidade, c.faixa,
         CAST(floor(datediff(p.data_fim, t.t_dat) / 7) AS INT) AS semana
  FROM hm.silver.transactions t JOIN clientes c ON c.customer_id = t.customer_id CROSS JOIN params p
),
refs AS (SELECT explode(sequence(p.ref_min, p.ref_max)) AS w FROM params p),
popularidade AS (
  SELECT r.w, v.faixa, v.article_id,
         row_number() OVER (PARTITION BY r.w, v.faixa ORDER BY sum(v.quantidade) DESC, v.article_id) AS posicao
  FROM refs r
  JOIN (SELECT semana, faixa, article_id, quantidade FROM base WHERE faixa <> 'geral'
        UNION ALL SELECT semana, 'geral', article_id, quantidade FROM base) v ON v.semana = r.w + 1
  GROUP BY r.w, v.faixa, v.article_id
),
alvo AS (
  SELECT DISTINCT b.customer_id, b.article_id, b.semana AS w, b.faixa
  FROM base b CROSS JOIN params p
  WHERE b.semana BETWEEN p.ref_min AND p.ref_max
    AND pmod(xxhash64(concat(b.customer_id, ':', p.semente)), 1000) < p.milesimos
),
por_cliente AS (
  -- unidade independente = cliente (soma das 8 semanas)
  SELECT a.customer_id, count(*) AS n,
         count_if(g.posicao <= 12) AS c0_12, count_if(f.posicao <= 12) AS c1_12,
         count_if(g.posicao <= 50) AS c0_50, count_if(f.posicao <= 50) AS c1_50
  FROM alvo a
  LEFT JOIN popularidade g ON g.w = a.w AND g.faixa = 'geral' AND g.article_id = a.article_id
  LEFT JOIN popularidade f ON f.w = a.w AND f.faixa = a.faixa AND f.article_id = a.article_id
  GROUP BY a.customer_id
),
pesos AS (
  SELECT pc.*, r.r,
         CASE WHEN u < 0.3679 THEN 0 WHEN u < 0.7358 THEN 1 WHEN u < 0.9197 THEN 2 WHEN u < 0.9810 THEN 3
              WHEN u < 0.9963 THEN 4 WHEN u < 0.9994 THEN 5 ELSE 6 END AS peso
  FROM por_cliente pc
  CROSS JOIN (SELECT explode(sequence(1, p.replicas)) AS r FROM params p) r
  CROSS JOIN LATERAL (SELECT pmod(xxhash64(concat(pc.customer_id, ':b', r.r)), 1000000) / 1000000.0 AS u)
),
replicas AS (
  SELECT r,
         100 * (sum(peso * c1_12) - sum(peso * c0_12)) / sum(peso * n) AS ganho_12,
         100 * (sum(peso * c1_50) - sum(peso * c0_50)) / sum(peso * n) AS ganho_50
  FROM pesos GROUP BY r
)
SELECT (SELECT count(*) FROM por_cliente) AS clientes,
       (SELECT sum(n) FROM por_cliente) AS compras_alvo,
       (SELECT round(100 * (sum(c1_12) - sum(c0_12)) / sum(n), 3) FROM por_cliente) AS ganho_12_pp,
       round(percentile(ganho_12, 0.025), 3) AS ganho_12_ic_inf, round(percentile(ganho_12, 0.975), 3) AS ganho_12_ic_sup,
       (SELECT round(100 * (sum(c1_50) - sum(c0_50)) / sum(n), 3) FROM por_cliente) AS ganho_50_pp,
       round(percentile(ganho_50, 0.025), 3) AS ganho_50_ic_inf, round(percentile(ganho_50, 0.975), 3) AS ganho_50_ic_sup,
       (SELECT round(100 * sum(c0_12) / sum(n), 3) FROM por_cliente) AS c0_12_pct,
       (SELECT round(100 * sum(c0_50) / sum(n), 3) FROM por_cliente) AS c0_50_pct
FROM replicas;
