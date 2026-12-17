-- E9 · "Cesta" em moda: quantas peças um cliente leva num dia, por canal.
-- Apoia a escolha das métricas do painel herdadas do Dunnhumby (spec, seção 11). Amostra, semanas 6–13. Só lê.
WITH params AS (
  SELECT DATE'2020-09-22' AS data_fim, 6 AS ref_min, 13 AS ref_max, 's1' AS semente, 100 AS milesimos
),
cliente_dia AS (
  SELECT t.customer_id, t.t_dat, t.sales_channel_id,
         count(DISTINCT t.article_id) AS pecas, sum(t.quantidade) AS unidades,
         sum(t.preco_x59000 * t.quantidade) AS valor_x59000
  FROM hm.silver.transactions t CROSS JOIN params p
  WHERE floor(datediff(p.data_fim, t.t_dat) / 7) BETWEEN p.ref_min AND p.ref_max
    AND pmod(xxhash64(concat(t.customer_id, ':', p.semente)), 1000) < p.milesimos
  GROUP BY t.customer_id, t.t_dat, t.sales_channel_id
)
SELECT sales_channel_id AS canal,
       count(*) AS clientes_dia,
       percentile(pecas, array(0.5, 0.75, 0.9, 0.99)) AS pecas_p50_75_90_99,
       round(avg(pecas), 2) AS pecas_media,
       round(100 * avg(CASE WHEN pecas = 1 THEN 1 ELSE 0 END), 1) AS pct_uma_peca,
       percentile(unidades, array(0.5, 0.9)) AS unidades_p50_90,
       percentile(valor_x59000, array(0.5, 0.9)) AS valor_x59000_p50_90
FROM cliente_dia
GROUP BY ROLLUP (sales_channel_id)
ORDER BY sales_channel_id;
