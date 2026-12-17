-- E7 · C4 ("quem comprou X levou Y"), versão leve.
-- Pares: duas peças diferentes compradas pelo mesmo cliente no mesmo dia, base inteira, nas P semanas antes de w.
-- Para cada peça, os M parceiros mais frequentes. Candidatas do cliente: parceiros das peças que ele
-- comprou nas 4 semanas antes de w (amostra). Só lê.
WITH params AS (
  SELECT DATE'2020-09-22' AS data_fim, 6 AS ref_min, 13 AS ref_max, 's1' AS semente, 100 AS milesimos,
         4 AS semanas_cliente
),
base AS (
  SELECT DISTINCT t.customer_id, t.t_dat, t.article_id,
         CAST(floor(datediff(p.data_fim, t.t_dat) / 7) AS INT) AS semana
  FROM hm.silver.transactions t CROSS JOIN params p
  WHERE floor(datediff(p.data_fim, t.t_dat) / 7) BETWEEN p.ref_min AND p.ref_max + 8
),
pares_semana AS (
  SELECT x.semana, x.article_id AS peca, y.article_id AS parceira, count(*) AS vezes
  FROM base x JOIN base y ON x.customer_id = y.customer_id AND x.t_dat = y.t_dat AND x.article_id <> y.article_id
  GROUP BY x.semana, x.article_id, y.article_id
),
refs AS (
  SELECT explode(sequence(p.ref_min, p.ref_max)) AS w FROM params p
),
janelas AS (
  SELECT explode(array(4, 8)) AS pj
),
parceiros AS (
  SELECT r.w, j.pj, ps.peca, ps.parceira,
         row_number() OVER (PARTITION BY r.w, j.pj, ps.peca ORDER BY sum(ps.vezes) DESC, ps.parceira) AS posicao
  FROM refs r CROSS JOIN janelas j
  JOIN pares_semana ps ON ps.semana BETWEEN r.w + 1 AND r.w + j.pj
  GROUP BY r.w, j.pj, ps.peca, ps.parceira
),
amostra AS (
  SELECT b.* FROM base b CROSS JOIN params p
  WHERE pmod(xxhash64(concat(b.customer_id, ':', p.semente)), 1000) < p.milesimos
),
recentes AS (
  SELECT DISTINCT r.w, a.customer_id, a.article_id
  FROM refs r CROSS JOIN params p
  JOIN amostra a ON a.semana BETWEEN r.w + 1 AND r.w + p.semanas_cliente
),
grade AS (
  SELECT j.pj, m.m FROM janelas j CROSS JOIN (SELECT explode(array(10, 20)) AS m) m
),
candidatas AS (
  SELECT DISTINCT g.pj, g.m, rc.w, rc.customer_id, pa.parceira AS article_id
  FROM grade g
  JOIN recentes rc ON true
  JOIN parceiros pa ON pa.w = rc.w AND pa.pj = g.pj AND pa.peca = rc.article_id AND pa.posicao <= g.m
),
compradores AS (
  SELECT DISTINCT customer_id, semana AS w FROM amostra a CROSS JOIN params p WHERE a.semana BETWEEN p.ref_min AND p.ref_max
),
alvo AS (
  SELECT DISTINCT customer_id, article_id, semana AS w FROM amostra a CROSS JOIN params p WHERE a.semana BETWEEN p.ref_min AND p.ref_max
),
cobertura AS (
  SELECT al.w, g.pj, g.m,
         100 * avg(CASE WHEN c.article_id IS NOT NULL THEN 1 ELSE 0 END) AS cob
  FROM alvo al CROSS JOIN grade g
  LEFT JOIN candidatas c ON c.pj = g.pj AND c.m = g.m AND c.w = al.w AND c.customer_id = al.customer_id AND c.article_id = al.article_id
  GROUP BY al.w, g.pj, g.m
),
n_cand AS (
  SELECT g.pj, g.m, co.w, co.customer_id, count(c.article_id) AS cand
  FROM compradores co CROSS JOIN grade g
  LEFT JOIN candidatas c ON c.pj = g.pj AND c.m = g.m AND c.w = co.w AND c.customer_id = co.customer_id
  GROUP BY g.pj, g.m, co.w, co.customer_id
),
resumo_cand AS (
  SELECT pj, m, percentile(cand, array(0.5, 0.9)) AS cand_mediana_p90, round(avg(cand), 1) AS cand_media
  FROM n_cand GROUP BY pj, m
)
SELECT c.pj AS semanas_pares, c.m AS parceiros_por_peca,
       round(avg(c.cob), 2) AS cob_media, round(min(c.cob), 2) AS cob_min, round(max(c.cob), 2) AS cob_max,
       r.cand_mediana_p90, r.cand_media
FROM cobertura c JOIN resumo_cand r ON r.pj = c.pj AND r.m = c.m
GROUP BY c.pj, c.m, r.cand_mediana_p90, r.cand_media
ORDER BY c.pj, c.m;
