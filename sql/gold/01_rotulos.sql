-- =====================================================================
-- Gold · rotulos_semana: o que cada cliente comprou de fato em cada semana avaliada (0–5) e de treino do O1 (6–8).
-- Grão: semana × cliente × peça (distinta). Base inteira; a amostra é aplicada na avaliação.
-- Também marca, por cliente e semana, o corte novo/recorrente (decisão nº 24) e o canal.
-- GRAVA (autorizado para a fase 4 em 17/12/2026).
-- =====================================================================
CREATE OR REPLACE TABLE hm.gold.rotulos_semana AS
WITH params AS (
  SELECT DATE'2020-09-22' AS data_fim, 8 AS ultima_semana_avaliada, 26 AS novo_semanas  -- 6–8: treino do O1 (nº 40)
),
tx AS (
  SELECT t.customer_id, t.article_id, t.quantidade, t.sales_channel_id,
         CAST(floor(datediff(p.data_fim, t.t_dat) / 7) AS INT) AS semana
  FROM hm.silver.transactions t CROSS JOIN params p
),
semana_cliente AS (
  SELECT customer_id, semana,
         CASE WHEN min(sales_channel_id) = max(sales_channel_id) THEN concat('canal ', min(sales_channel_id))
              ELSE 'os dois' END AS canal
  FROM tx GROUP BY customer_id, semana
),
corte AS (
  SELECT s.customer_id, s.semana, s.canal,
         CASE WHEN count(h.semana) > 0 THEN 'recorrente' ELSE 'novo' END AS tipo_cliente
  FROM semana_cliente s CROSS JOIN params p
  LEFT JOIN semana_cliente h
    ON h.customer_id = s.customer_id AND h.semana BETWEEN s.semana + 1 AND s.semana + p.novo_semanas
  WHERE s.semana <= p.ultima_semana_avaliada
  GROUP BY s.customer_id, s.semana, s.canal
)
SELECT t.semana, t.customer_id, t.article_id, sum(t.quantidade) AS unidades,
       c.tipo_cliente, c.canal
FROM tx t
JOIN corte c ON c.customer_id = t.customer_id AND c.semana = t.semana
GROUP BY t.semana, t.customer_id, t.article_id, c.tipo_cliente, c.canal;
