-- =====================================================================
-- Gold · decisão do híbrido O1h (decisão nº 45): só leitura, semana 1 (validação), amostra s1.
-- O1  = 12 primeiras de hm.gold.scores_o1_validacao (notebooks/04_recomendacao/validar_hibrido_o1.py), mesma regra
--       de empate de 02_listas_o1.sql; AP@12 pela mesma fórmula de 04_avaliacao.sql.
-- O0a = AP@12 já gravado em hm.gold.ap_cliente (semana 1, base inteira), filtrado aos clientes da amostra.
-- O1h = O1 para recorrente, O0a para novo (tipo_cliente da fase 4, decisão nº 24).
-- Saída: MAP@12 por corte e as diferenças O1h − O1 e O1 − O0a com IC 95% (bootstrap de Poisson por cliente,
-- 200 réplicas, semente 'b', como 05_bootstrap.sql). Critério: O1h vira a lista final se MAP O1h > MAP O1 (total).
-- =====================================================================
WITH params AS (SELECT 1 AS semana, 's1' AS semente, 100 AS milesimos, 12 AS tamanho_lista, 200 AS replicas),
rot AS (
  SELECT r.* FROM hm.gold.rotulos_semana r CROSS JOIN params p
  WHERE r.semana = p.semana AND pmod(xxhash64(concat(r.customer_id, ':', p.semente)), 1000) < p.milesimos
),
clientes AS (
  SELECT customer_id, count(*) AS n_rotulos, max(tipo_cliente) AS tipo_cliente FROM rot GROUP BY customer_id
),
lista_o1 AS (
  SELECT customer_id, article_id,
         row_number() OVER (PARTITION BY customer_id ORDER BY score DESC, article_id) AS posicao
  FROM hm.gold.scores_o1_validacao s CROSS JOIN params p WHERE s.semana = p.semana
),
marcadas AS (
  SELECT l.customer_id, l.posicao, CASE WHEN r.article_id IS NOT NULL THEN 1 ELSE 0 END AS acerto
  FROM lista_o1 l CROSS JOIN params p
  LEFT JOIN rot r ON r.customer_id = l.customer_id AND r.article_id = l.article_id
  WHERE l.posicao <= p.tamanho_lista
),
precisao AS (
  SELECT *, sum(acerto) OVER (PARTITION BY customer_id ORDER BY posicao) AS acertos_ate_k FROM marcadas
),
ap_o1 AS (
  SELECT customer_id, sum(CASE WHEN acerto = 1 THEN acertos_ate_k / posicao ELSE 0 END) AS soma_precisao
  FROM precisao GROUP BY customer_id
),
por_cliente AS (
  SELECT c.customer_id, c.tipo_cliente,
         coalesce(o.soma_precisao, 0) / least(c.n_rotulos, p.tamanho_lista) AS ap_o1,
         a.ap12 AS ap_o0a
  FROM clientes c CROSS JOIN params p
  LEFT JOIN ap_o1 o ON o.customer_id = c.customer_id
  JOIN hm.gold.ap_cliente a ON a.customer_id = c.customer_id AND a.semana = p.semana AND a.lista = 'O0a' AND a.escopo = 'base'
),
com_h AS (
  SELECT *, CASE WHEN tipo_cliente = 'novo' THEN ap_o0a ELSE ap_o1 END AS ap_o1h FROM por_cliente
),
cortes AS (
  SELECT *, 'total' AS corte FROM com_h UNION ALL SELECT *, tipo_cliente FROM com_h
),
resumo AS (
  SELECT corte, count(*) AS clientes, avg(ap_o0a) AS map_o0a, avg(ap_o1) AS map_o1, avg(ap_o1h) AS map_o1h
  FROM cortes GROUP BY corte
),
valores AS (
  SELECT corte, customer_id, 'O1h − O1' AS comparacao, ap_o1h - ap_o1 AS dif FROM cortes
  UNION ALL SELECT corte, customer_id, 'O1 − O0a', ap_o1 - ap_o0a FROM cortes
),
replicas AS (
  SELECT v.corte, v.comparacao, r.r,
         sum(peso * v.dif) / sum(peso) AS dif_r
  FROM valores v
  CROSS JOIN (SELECT explode(sequence(1, p.replicas)) AS r FROM params p) r
  CROSS JOIN LATERAL (SELECT pmod(xxhash64(concat(v.customer_id, ':b', r.r)), 1000000) / 1000000.0 AS u)
  CROSS JOIN LATERAL (SELECT CASE WHEN u < 0.3679 THEN 0 WHEN u < 0.7358 THEN 1 WHEN u < 0.9197 THEN 2
                                  WHEN u < 0.9810 THEN 3 WHEN u < 0.9963 THEN 4 WHEN u < 0.9994 THEN 5 ELSE 6 END AS peso)
  GROUP BY v.corte, v.comparacao, r.r
),
ic AS (
  SELECT corte, comparacao, percentile(dif_r, 0.025) AS ic_inf, percentile(dif_r, 0.975) AS ic_sup
  FROM replicas GROUP BY corte, comparacao
)
SELECT r.corte, r.clientes, round(r.map_o0a, 5) AS map_o0a, round(r.map_o1, 5) AS map_o1, round(r.map_o1h, 5) AS map_o1h,
       i.comparacao,
       round(CASE WHEN i.comparacao = 'O1h − O1' THEN r.map_o1h - r.map_o1 ELSE r.map_o1 - r.map_o0a END, 5) AS diferenca,
       round(i.ic_inf, 5) AS ic_inf, round(i.ic_sup, 5) AS ic_sup
FROM resumo r JOIN ic i ON i.corte = r.corte
ORDER BY r.corte, i.comparacao
