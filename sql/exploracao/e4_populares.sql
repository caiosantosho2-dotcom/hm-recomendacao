-- E4 · C0 (mais vendidas, iguais para todos): cobertura das K primeiras, popularidade em L semanas.
-- Também: teto de peças novas (compras-alvo de peças sem nenhuma venda antes da semana).
-- Popularidade na base inteira; compras-alvo na amostra (decisão nº 19). Só lê.
WITH params AS (
  SELECT DATE'2020-09-22' AS data_fim, 6 AS ref_min, 13 AS ref_max, 's1' AS semente, 100 AS milesimos
),
base AS (
  SELECT t.customer_id, t.article_id, t.quantidade,
         CAST(floor(datediff(p.data_fim, t.t_dat) / 7) AS INT) AS semana
  FROM hm.silver.transactions t CROSS JOIN params p
),
venda_semana AS (
  SELECT semana, article_id, sum(quantidade) AS unidades FROM base GROUP BY semana, article_id
),
refs AS (
  SELECT explode(sequence(p.ref_min, p.ref_max)) AS w FROM params p
),
janelas AS (
  SELECT explode(array(1, 2, 4)) AS l
),
popularidade AS (
  SELECT r.w, j.l, v.article_id,
         row_number() OVER (PARTITION BY r.w, j.l ORDER BY sum(v.unidades) DESC, v.article_id) AS posicao
  FROM refs r CROSS JOIN janelas j
  JOIN venda_semana v ON v.semana BETWEEN r.w + 1 AND r.w + j.l
  GROUP BY r.w, j.l, v.article_id
),
alvo AS (
  SELECT DISTINCT b.customer_id, b.article_id, b.semana AS w
  FROM base b CROSS JOIN params p
  WHERE b.semana BETWEEN p.ref_min AND p.ref_max
    AND pmod(xxhash64(concat(b.customer_id, ':', p.semente)), 1000) < p.milesimos
),
primeira_venda AS (
  SELECT article_id, max(semana) AS semana_primeira_venda FROM venda_semana GROUP BY article_id
),
cobertura AS (
  SELECT a.w, j.l, k.k,
         100 * avg(CASE WHEN po.posicao <= k.k THEN 1 ELSE 0 END) AS cob
  FROM alvo a
  CROSS JOIN janelas j
  CROSS JOIN (SELECT explode(array(12, 50, 100, 200, 500)) AS k) k
  LEFT JOIN popularidade po ON po.w = a.w AND po.l = j.l AND po.article_id = a.article_id
  GROUP BY a.w, j.l, k.k
),
teto AS (
  SELECT a.w, 100 * avg(CASE WHEN pv.semana_primeira_venda <= a.w THEN 1 ELSE 0 END) AS pct_novas
  FROM alvo a JOIN primeira_venda pv ON pv.article_id = a.article_id
  GROUP BY a.w
)
SELECT 'C0' AS medida, l, k,
       round(avg(cob), 2) AS media, round(min(cob), 2) AS minimo, round(max(cob), 2) AS maximo
FROM cobertura GROUP BY l, k
UNION ALL
SELECT 'teto_pecas_novas', NULL, NULL, round(avg(pct_novas), 2), round(min(pct_novas), 2), round(max(pct_novas), 2)
FROM teto
ORDER BY medida, l, k;
