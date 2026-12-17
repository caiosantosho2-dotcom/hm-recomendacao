-- E2 · C2 (recompra) e E3 · C3 (outra cor do mesmo modelo): cobertura e candidatas por janela N.
-- Decisão que apoia: quantas semanas de histórico usar na C2 e na C3.
-- Parâmetros: config/exploracao.yaml. Só lê.

-- Bloco 1: cobertura. Para cada compra-alvo, há quantas semanas o cliente comprou
-- a mesma peça (gap_peca) e o mesmo modelo, qualquer cor (gap_modelo)?
-- C2 cobre se gap_peca <= N; C2+C3 cobre se gap_modelo <= N.
WITH params AS (
  SELECT DATE'2020-09-22' AS data_fim, 6 AS ref_min, 13 AS ref_max, 's1' AS semente, 100 AS milesimos
),
amostra AS (
  SELECT t.customer_id, t.article_id, a.product_code,
         CAST(floor(datediff(p.data_fim, t.t_dat) / 7) AS INT) AS semana
  FROM hm.silver.transactions t
  JOIN hm.silver.articles a ON a.article_id = t.article_id
  CROSS JOIN params p
  WHERE pmod(xxhash64(concat(t.customer_id, ':', p.semente)), 1000) < p.milesimos
),
alvo AS (
  SELECT DISTINCT a.customer_id, a.article_id, a.product_code, a.semana AS w
  FROM amostra a CROSS JOIN params p
  WHERE a.semana BETWEEN p.ref_min AND p.ref_max
),
gaps AS (
  SELECT al.w, al.customer_id, al.article_id,
         min(CASE WHEN h.article_id = al.article_id THEN h.semana END) - al.w AS gap_peca,
         min(h.semana) - al.w AS gap_modelo
  FROM alvo al
  LEFT JOIN amostra h ON h.customer_id = al.customer_id AND h.product_code = al.product_code AND h.semana > al.w
  GROUP BY al.w, al.customer_id, al.article_id
),
por_semana AS (
  SELECT w, n, count(*) AS compras_alvo,
         100 * avg(CASE WHEN gap_peca   <= n THEN 1 ELSE 0 END) AS cob_c2,
         100 * avg(CASE WHEN gap_modelo <= n THEN 1 ELSE 0 END) AS cob_c2_c3
  FROM gaps CROSS JOIN (SELECT explode(array(1, 2, 3, 4, 6, 8, 12, 26, 52)) AS n)
  GROUP BY w, n
)
SELECT n,
       sum(compras_alvo) AS compras_alvo_8_semanas,
       round(avg(cob_c2), 2) AS cob_c2_media, round(min(cob_c2), 2) AS cob_c2_min, round(max(cob_c2), 2) AS cob_c2_max,
       round(avg(cob_c2_c3), 2) AS cob_c2_c3_media, round(min(cob_c2_c3), 2) AS cob_c2_c3_min, round(max(cob_c2_c3), 2) AS cob_c2_c3_max
FROM por_semana
GROUP BY n
ORDER BY n;

-- Bloco 2: candidatas por cliente. Para cada comprador da semana w:
-- C2 = peças distintas que ele comprou nas N semanas antes;
-- C2+C3 = todas as peças do catálogo dos modelos que ele comprou nas N semanas antes.
WITH params AS (
  SELECT DATE'2020-09-22' AS data_fim, 6 AS ref_min, 13 AS ref_max, 's1' AS semente, 100 AS milesimos
),
amostra AS (
  SELECT t.customer_id, t.article_id, a.product_code,
         CAST(floor(datediff(p.data_fim, t.t_dat) / 7) AS INT) AS semana
  FROM hm.silver.transactions t
  JOIN hm.silver.articles a ON a.article_id = t.article_id
  CROSS JOIN params p
  WHERE pmod(xxhash64(concat(t.customer_id, ':', p.semente)), 1000) < p.milesimos
),
compradores AS (
  SELECT DISTINCT a.customer_id, a.semana AS w
  FROM amostra a CROSS JOIN params p
  WHERE a.semana BETWEEN p.ref_min AND p.ref_max
),
historico AS (
  SELECT c.w, c.customer_id, h.article_id, h.product_code, min(h.semana) - c.w AS gap
  FROM compradores c JOIN amostra h ON h.customer_id = c.customer_id AND h.semana > c.w
  GROUP BY c.w, c.customer_id, h.article_id, h.product_code
),
variacoes AS (
  SELECT product_code, count(*) AS pecas_no_modelo FROM hm.silver.articles GROUP BY product_code
),
por_cliente AS (
  SELECT c.w, c.customer_id, j.n,
         count(DISTINCT CASE WHEN h.gap <= j.n THEN h.article_id END) AS cand_c2
  FROM compradores c
  CROSS JOIN (SELECT explode(array(1, 2, 3, 4, 6, 8, 12, 26, 52)) AS n) j
  LEFT JOIN historico h ON h.w = c.w AND h.customer_id = c.customer_id
  GROUP BY c.w, c.customer_id, j.n
),
modelos_cliente AS (
  SELECT c.w, c.customer_id, j.n, coalesce(sum(v.pecas_no_modelo), 0) AS cand_c2_c3
  FROM compradores c
  CROSS JOIN (SELECT explode(array(1, 2, 3, 4, 6, 8, 12, 26, 52)) AS n) j
  LEFT JOIN (SELECT w, customer_id, product_code, min(gap) AS gap_modelo
             FROM historico GROUP BY w, customer_id, product_code) m
    ON m.w = c.w AND m.customer_id = c.customer_id AND m.gap_modelo <= j.n
  LEFT JOIN variacoes v ON v.product_code = m.product_code
  GROUP BY c.w, c.customer_id, j.n
)
SELECT p.n,
       percentile(p.cand_c2, array(0.5, 0.9)) AS cand_c2_mediana_p90,
       round(avg(p.cand_c2), 1) AS cand_c2_media,
       percentile(m.cand_c2_c3, array(0.5, 0.9)) AS cand_c2_c3_mediana_p90,
       round(avg(m.cand_c2_c3), 1) AS cand_c2_c3_media
FROM por_cliente p
JOIN modelos_cliente m ON m.w = p.w AND m.customer_id = p.customer_id AND m.n = p.n
GROUP BY p.n
ORDER BY p.n;
