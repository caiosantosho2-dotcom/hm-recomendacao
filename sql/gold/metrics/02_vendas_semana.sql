-- =====================================================================
-- Gold do painel · vendas_semana (aba 1, evolução semanal).
-- Grão: semana (0–103) × canal ('todos', 'canal 1', 'canal 2').
-- valor_x59000 = soma de preço × 59.000 × quantidade: escala relativa, não é moeda (decisão nº 29).
-- Cesta = cliente-dia-canal (decisão nº 22). Ano anterior = semana + 52 (existe só para as semanas 0–51).
-- Aditivas: valor, peças e cestas (o canal faz parte da cesta). Não aditiva: clientes (não soma entre
-- canais nem entre semanas). Razões (ticket, peças por cesta e por cliente) recalculam em cada recorte.
-- GRAVA (autorizado para a fase 3 em 17/12/2026).
-- =====================================================================
CREATE OR REPLACE TABLE hm.gold.vendas_semana AS
WITH params AS (
  SELECT DATE'2020-09-22' AS data_fim, 103 AS ultima_semana, 52 AS semanas_aa
),
tx AS (
  SELECT CAST(datediff(p.data_fim, t.t_dat) DIV 7 AS INT) AS semana,
         concat('canal ', t.sales_channel_id) AS canal,
         t.customer_id, t.t_dat, t.sales_channel_id, t.quantidade,
         CAST(t.preco_x59000 AS DECIMAL(38, 0)) * t.quantidade AS valor
  FROM hm.silver.transactions t CROSS JOIN params p
  WHERE datediff(p.data_fim, t.t_dat) DIV 7 <= p.ultima_semana
),
base AS (
  SELECT semana,
         coalesce(canal, 'todos') AS canal,
         sum(valor) AS valor_x59000,
         sum(quantidade) AS pecas,
         count(DISTINCT customer_id) AS clientes,
         count(DISTINCT customer_id, t_dat, sales_channel_id) AS cestas
  FROM tx
  GROUP BY GROUPING SETS ((semana, canal), (semana))
)
SELECT b.semana,
       date_sub(p.data_fim, 7 * b.semana + 6) AS data_ini,
       date_sub(p.data_fim, 7 * b.semana) AS data_fim,
       b.canal,
       b.valor_x59000, b.pecas, b.clientes, b.cestas,
       hm.gold.razao(b.valor_x59000, b.cestas) AS ticket_x59000,
       hm.gold.razao(b.pecas, b.cestas) AS pecas_por_cesta,
       hm.gold.razao(b.pecas, b.clientes) AS pecas_por_cliente,
       a.valor_x59000 AS valor_x59000_aa,
       a.pecas AS pecas_aa,
       a.clientes AS clientes_aa,
       a.cestas AS cestas_aa,
       hm.gold.variacao(b.valor_x59000, a.valor_x59000) AS var_valor_aa,
       hm.gold.variacao(b.pecas, a.pecas) AS var_pecas_aa,
       hm.gold.variacao(b.clientes, a.clientes) AS var_clientes_aa
FROM base b
CROSS JOIN params p
LEFT JOIN base a ON a.semana = b.semana + p.semanas_aa AND a.canal = b.canal;
