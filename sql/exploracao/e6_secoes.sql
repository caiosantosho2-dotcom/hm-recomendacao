-- E6 · C5 (mais vendidas da última semana nas seções em que o cliente comprou nas N semanas antes).
-- Seção = section_no. Popularidade por seção na base inteira (L = 1); clientes da amostra. Só lê.
WITH params AS (
  SELECT DATE'2020-09-22' AS data_fim, 6 AS ref_min, 13 AS ref_max, 's1' AS semente, 100 AS milesimos
),
base AS (
  SELECT t.customer_id, t.article_id, t.quantidade, a.section_no,
         CAST(floor(datediff(p.data_fim, t.t_dat) / 7) AS INT) AS semana
  FROM hm.silver.transactions t
  JOIN hm.silver.articles a ON a.article_id = t.article_id
  CROSS JOIN params p
),
refs AS (
  SELECT explode(sequence(p.ref_min, p.ref_max)) AS w FROM params p
),
pop_secao AS (
  SELECT r.w, b.section_no, b.article_id,
         row_number() OVER (PARTITION BY r.w, b.section_no ORDER BY sum(b.quantidade) DESC, b.article_id) AS posicao
  FROM refs r JOIN base b ON b.semana = r.w + 1
  GROUP BY r.w, b.section_no, b.article_id
),
tam_secao AS (
  SELECT w, section_no, count(*) AS pecas_vendidas FROM pop_secao GROUP BY w, section_no
),
amostra AS (
  SELECT b.* FROM base b CROSS JOIN params p
  WHERE pmod(xxhash64(concat(b.customer_id, ':', p.semente)), 1000) < p.milesimos
),
compradores AS (
  SELECT DISTINCT a.customer_id, a.semana AS w
  FROM amostra a CROSS JOIN params p WHERE a.semana BETWEEN p.ref_min AND p.ref_max
),
secoes_cliente AS (
  -- há quantas semanas o cliente comprou em cada seção (a mais recente)
  SELECT c.w, c.customer_id, h.section_no, min(h.semana) - c.w AS gap
  FROM compradores c JOIN amostra h ON h.customer_id = c.customer_id AND h.semana > c.w
  GROUP BY c.w, c.customer_id, h.section_no
),
alvo AS (
  SELECT DISTINCT a.customer_id, a.article_id, a.section_no, a.semana AS w
  FROM amostra a CROSS JOIN params p WHERE a.semana BETWEEN p.ref_min AND p.ref_max
),
grade AS (
  SELECT n.n, k.k FROM (SELECT explode(array(4, 12, 26)) AS n) n CROSS JOIN (SELECT explode(array(12, 50)) AS k) k
),
cobertura AS (
  SELECT al.w, g.n, g.k,
         100 * avg(CASE WHEN sc.gap <= g.n AND ps.posicao <= g.k THEN 1 ELSE 0 END) AS cob
  FROM alvo al CROSS JOIN grade g
  LEFT JOIN secoes_cliente sc ON sc.w = al.w AND sc.customer_id = al.customer_id AND sc.section_no = al.section_no
  LEFT JOIN pop_secao ps ON ps.w = al.w AND ps.section_no = al.section_no AND ps.article_id = al.article_id
  GROUP BY al.w, g.n, g.k
),
candidatas AS (
  SELECT c.w, c.customer_id, g.n, g.k,
         coalesce(sum(CASE WHEN sc.gap <= g.n THEN least(g.k, ts.pecas_vendidas) END), 0) AS cand
  FROM compradores c CROSS JOIN grade g
  LEFT JOIN secoes_cliente sc ON sc.w = c.w AND sc.customer_id = c.customer_id
  LEFT JOIN tam_secao ts ON ts.w = c.w AND ts.section_no = sc.section_no
  GROUP BY c.w, c.customer_id, g.n, g.k
),
resumo_cand AS (
  SELECT n, k, percentile(cand, array(0.5, 0.9)) AS cand_mediana_p90, round(avg(cand), 1) AS cand_media
  FROM candidatas GROUP BY n, k
)
SELECT c.n, c.k,
       round(avg(c.cob), 2) AS cob_media, round(min(c.cob), 2) AS cob_min, round(max(c.cob), 2) AS cob_max,
       r.cand_mediana_p90, r.cand_media
FROM cobertura c JOIN resumo_cand r ON r.n = c.n AND r.k = c.k
GROUP BY c.n, c.k, r.cand_mediana_p90, r.cand_media
ORDER BY c.n, c.k;
