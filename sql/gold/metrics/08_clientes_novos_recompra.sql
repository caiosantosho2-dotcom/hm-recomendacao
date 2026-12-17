-- =====================================================================
-- Gold do painel · clientes_novos_recompra (aba 1, quem são os novos e quantos voltam).
-- Grão: mês (abr/2019 a ago/2020, meses completos) × tipo_cliente ('todos', 'novo', 'recorrente').
-- Novo = sem compra nos 182 dias (26 semanas) antes da 1ª compra do mês (mesma regra da nº 24; decisão nº 34).
-- Começa em abr/2019: antes disso a base não tem 26 semanas de histórico e todo mundo pareceria novo.
-- Recompra = outro dia de compra em até 56 dias depois da 1ª compra do mês. Só é medida nos meses cujo
-- último dia + 56 dias ainda cabe na base (até jun/2020); julho e agosto de 2020 ficam nulos.
-- Clientes é semiaditiva: soma entre tipos dentro do mês, nunca entre meses.
-- GRAVA (autorizado para a fase 3 em 17/12/2026).
-- =====================================================================
CREATE OR REPLACE TABLE hm.gold.clientes_novos_recompra AS
WITH params AS (
  SELECT DATE'2018-09-20' AS data_inicio_base, DATE'2020-09-22' AS data_fim,
         182 AS novo_dias, 56 AS recompra_dias
),
dias AS (
  SELECT customer_id, t_dat FROM hm.silver.transactions GROUP BY customer_id, t_dat
),
seq AS (
  SELECT customer_id, t_dat,
         trunc(t_dat, 'MM') AS mes,
         lag(t_dat) OVER (PARTITION BY customer_id ORDER BY t_dat) AS dia_anterior,
         lead(t_dat) OVER (PARTITION BY customer_id ORDER BY t_dat) AS dia_seguinte
  FROM dias
),
primeira_do_mes AS (
  SELECT s.*, row_number() OVER (PARTITION BY customer_id, mes ORDER BY t_dat) AS ordem
  FROM seq s
),
cliente_mes AS (
  SELECT f.mes,
         CASE WHEN f.dia_anterior IS NULL OR datediff(f.t_dat, f.dia_anterior) > p.novo_dias
              THEN 'novo' ELSE 'recorrente' END AS tipo_cliente,
         f.dia_seguinte IS NOT NULL AND datediff(f.dia_seguinte, f.t_dat) <= p.recompra_dias AS recomprou,
         date_add(last_day(f.mes), p.recompra_dias) <= p.data_fim AS recompra_observavel
  FROM primeira_do_mes f CROSS JOIN params p
  WHERE f.ordem = 1
    AND f.mes >= trunc(date_add(p.data_inicio_base, p.novo_dias + 31), 'MM')
    AND last_day(f.mes) <= p.data_fim
),
base AS (
  SELECT mes, coalesce(tipo_cliente, 'todos') AS tipo_cliente,
         count(*) AS clientes,
         CASE WHEN min(recompra_observavel) THEN count_if(recomprou) END AS clientes_recompra
  FROM cliente_mes
  GROUP BY GROUPING SETS ((mes, tipo_cliente), (mes))
)
SELECT b.mes, b.tipo_cliente, b.clientes, b.clientes_recompra,
       hm.gold.razao(b.clientes, t.clientes) AS part_clientes,
       hm.gold.razao(b.clientes_recompra, b.clientes) AS taxa_recompra_8s
FROM base b
JOIN base t ON t.mes = b.mes AND t.tipo_cliente = 'todos';
