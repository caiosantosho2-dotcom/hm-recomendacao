-- =====================================================================
-- Gold do painel · kpi_periodo (aba 1, cartões "últimas N semanas" contra o ano anterior).
-- Grão: período (de hm.gold.dim_periodo) × canal ('todos', 'canal 1', 'canal 2').
-- Existe à parte de vendas_semana porque clientes e cestas distintos não somam entre semanas (decisão nº 30).
-- Mesmas definições de vendas_semana: valor_x59000, cesta = cliente-dia-canal.
-- GRAVA (autorizado para a fase 3 em 17/12/2026).
-- =====================================================================
CREATE OR REPLACE TABLE hm.gold.kpi_periodo AS
WITH params AS (
  SELECT DATE'2020-09-22' AS data_fim
),
tx AS (
  SELECT CAST(datediff(p.data_fim, t.t_dat) DIV 7 AS INT) AS semana,
         concat('canal ', t.sales_channel_id) AS canal,
         t.customer_id, t.t_dat, t.sales_channel_id, t.quantidade,
         CAST(t.preco_x59000 AS DECIMAL(38, 0)) * t.quantidade AS valor
  FROM hm.silver.transactions t CROSS JOIN params p
),
marcado AS (
  SELECT d.periodo, 'atual' AS lado, t.*
  FROM tx t JOIN hm.gold.dim_periodo d ON t.semana BETWEEN d.semana_ini AND d.semana_fim
  UNION ALL
  SELECT d.periodo, 'aa' AS lado, t.*
  FROM tx t JOIN hm.gold.dim_periodo d ON t.semana BETWEEN d.semana_ini_aa AND d.semana_fim_aa
),
base AS (
  SELECT periodo, lado,
         coalesce(canal, 'todos') AS canal,
         sum(valor) AS valor_x59000,
         sum(quantidade) AS pecas,
         count(DISTINCT customer_id) AS clientes,
         count(DISTINCT customer_id, t_dat, sales_channel_id) AS cestas
  FROM marcado
  GROUP BY GROUPING SETS ((periodo, lado, canal), (periodo, lado))
)
SELECT b.periodo, d.semanas, d.data_ini, d.data_fim, d.data_ini_aa, d.data_fim_aa, b.canal,
       b.valor_x59000, b.pecas, b.clientes, b.cestas,
       hm.gold.razao(b.valor_x59000, b.cestas) AS ticket_x59000,
       hm.gold.razao(b.pecas, b.cestas) AS pecas_por_cesta,
       hm.gold.razao(b.pecas, b.clientes) AS pecas_por_cliente,
       hm.gold.razao(b.cestas, b.clientes) AS cestas_por_cliente,
       a.valor_x59000 AS valor_x59000_aa, a.pecas AS pecas_aa, a.clientes AS clientes_aa, a.cestas AS cestas_aa,
       hm.gold.razao(a.valor_x59000, a.cestas) AS ticket_x59000_aa,
       hm.gold.razao(a.pecas, a.clientes) AS pecas_por_cliente_aa,
       hm.gold.variacao(b.valor_x59000, a.valor_x59000) AS var_valor_aa,
       hm.gold.variacao(b.pecas, a.pecas) AS var_pecas_aa,
       hm.gold.variacao(b.clientes, a.clientes) AS var_clientes_aa,
       hm.gold.variacao(b.cestas, a.cestas) AS var_cestas_aa,
       hm.gold.variacao(hm.gold.razao(b.valor_x59000, b.cestas), hm.gold.razao(a.valor_x59000, a.cestas)) AS var_ticket_aa,
       hm.gold.razao(b.valor_x59000, t.valor_x59000) AS part_valor_canal
FROM base b
JOIN hm.gold.dim_periodo d ON d.periodo = b.periodo
LEFT JOIN base a ON a.periodo = b.periodo AND a.canal = b.canal AND a.lado = 'aa'
LEFT JOIN base t ON t.periodo = b.periodo AND t.lado = 'atual' AND t.canal = 'todos'
WHERE b.lado = 'atual';
