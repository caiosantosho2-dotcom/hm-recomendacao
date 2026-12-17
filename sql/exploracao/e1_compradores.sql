-- E1 · Quem compra na semana de referência: recorrente ou sem histórico?
-- Decisão que apoia: peso das fontes C0/C1 (cliente sem histórico) contra C2–C5.
-- Parâmetros: config/exploracao.yaml (semanas 6–13, semente s1, 10%). Só lê.
-- Saída: uma linha por semana de referência; % de compradores com compra nas N semanas anteriores.
WITH params AS (
  SELECT DATE'2020-09-22' AS data_fim, 6 AS ref_min, 13 AS ref_max, 's1' AS semente, 100 AS milesimos
),
amostra AS (
  SELECT t.customer_id, t.sales_channel_id,
         CAST(floor(datediff(p.data_fim, t.t_dat) / 7) AS INT) AS semana
  FROM hm.silver.transactions t CROSS JOIN params p
  WHERE pmod(xxhash64(concat(t.customer_id, ':', p.semente)), 1000) < p.milesimos
),
semanas_cliente AS (
  SELECT customer_id, semana,
         CASE WHEN min(sales_channel_id) = max(sales_channel_id) THEN concat('canal ', min(sales_channel_id))
              ELSE 'os dois' END AS canal
  FROM amostra GROUP BY customer_id, semana
),
alvo AS (
  SELECT s.customer_id, s.semana AS w, s.canal
  FROM semanas_cliente s CROSS JOIN params p
  WHERE s.semana BETWEEN p.ref_min AND p.ref_max
),
intervalo AS (
  -- semanas desde a compra anterior mais recente (NULL = nenhuma compra antes)
  SELECT a.customer_id, a.w, a.canal, min(h.semana) - a.w AS gap
  FROM alvo a LEFT JOIN semanas_cliente h ON h.customer_id = a.customer_id AND h.semana > a.w
  GROUP BY a.customer_id, a.w, a.canal
)
SELECT w,
       count(*) AS compradores,
       round(100 * avg(CASE WHEN gap <= 1  THEN 1 ELSE 0 END), 1) AS pct_rec_1,
       round(100 * avg(CASE WHEN gap <= 2  THEN 1 ELSE 0 END), 1) AS pct_rec_2,
       round(100 * avg(CASE WHEN gap <= 4  THEN 1 ELSE 0 END), 1) AS pct_rec_4,
       round(100 * avg(CASE WHEN gap <= 8  THEN 1 ELSE 0 END), 1) AS pct_rec_8,
       round(100 * avg(CASE WHEN gap <= 12 THEN 1 ELSE 0 END), 1) AS pct_rec_12,
       round(100 * avg(CASE WHEN gap <= 26 THEN 1 ELSE 0 END), 1) AS pct_rec_26,
       round(100 * avg(CASE WHEN gap <= 52 THEN 1 ELSE 0 END), 1) AS pct_rec_52,
       round(100 * avg(CASE WHEN gap IS NULL THEN 1 ELSE 0 END), 1) AS pct_sem_historico,
       round(100 * avg(CASE WHEN canal = 'canal 1' THEN 1 ELSE 0 END), 1) AS pct_so_canal1,
       round(100 * avg(CASE WHEN canal = 'canal 2' THEN 1 ELSE 0 END), 1) AS pct_so_canal2,
       round(100 * avg(CASE WHEN canal = 'canal 1' AND gap IS NULL THEN 1 ELSE 0 END)
             / nullif(avg(CASE WHEN canal = 'canal 1' THEN 1 ELSE 0 END), 0), 1) AS pct_sem_hist_canal1,
       round(100 * avg(CASE WHEN canal = 'canal 2' AND gap IS NULL THEN 1 ELSE 0 END)
             / nullif(avg(CASE WHEN canal = 'canal 2' THEN 1 ELSE 0 END), 0), 1) AS pct_sem_hist_canal2
FROM intervalo
GROUP BY w
ORDER BY w;
