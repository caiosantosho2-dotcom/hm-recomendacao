-- =====================================================================
-- Gold do painel · mix_departamento (aba 2, o que puxa a venda).
-- Grão: período × canal ('todos', 'canal 1', 'canal 2') × dimensão × item.
-- Dimensões (decisão nº 31): grupo (index_group_name), linha (garment_group_name),
-- departamento (departamento_rotulo = nome · seção), tipo (product_type_name), cor (perceived_colour_master_name).
-- Participação = valor do item / valor do período-canal (a soma dentro de cada dimensão é 1).
-- Aditivas: valor, peças. Participação e variação recalculam em cada recorte.
-- GRAVA (autorizado para a fase 3 em 17/12/2026).
-- =====================================================================
CREATE OR REPLACE TABLE hm.gold.mix_departamento AS
WITH params AS (
  SELECT DATE'2020-09-22' AS data_fim
),
tx AS (
  SELECT CAST(datediff(p.data_fim, t.t_dat) DIV 7 AS INT) AS semana,
         concat('canal ', t.sales_channel_id) AS canal,
         t.article_id, t.quantidade,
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
por_peca AS (
  SELECT periodo, lado, coalesce(canal, 'todos') AS canal, article_id,
         sum(valor) AS valor, sum(quantidade) AS pecas
  FROM marcado
  GROUP BY GROUPING SETS ((periodo, lado, canal, article_id), (periodo, lado, article_id))
),
por_item AS (
  SELECT pp.periodo, pp.lado, pp.canal, s.dimensao, s.item,
         sum(pp.valor) AS valor, sum(pp.pecas) AS pecas, count(*) AS pecas_distintas
  FROM por_peca pp
  JOIN hm.silver.articles a ON a.article_id = pp.article_id
  LATERAL VIEW stack(5,
    'grupo', a.index_group_name,
    'linha', a.garment_group_name,
    'departamento', a.departamento_rotulo,
    'tipo', a.product_type_name,
    'cor', a.perceived_colour_master_name) s AS dimensao, item
  GROUP BY pp.periodo, pp.lado, pp.canal, s.dimensao, s.item
),
total AS (
  SELECT periodo, lado, canal, dimensao, sum(valor) AS valor_total, sum(pecas) AS pecas_total
  FROM por_item GROUP BY periodo, lado, canal, dimensao
),
atual AS (
  SELECT i.*, hm.gold.razao(i.valor, t.valor_total) AS part_valor, hm.gold.razao(i.pecas, t.pecas_total) AS part_pecas
  FROM por_item i JOIN total t USING (periodo, lado, canal, dimensao)
)
SELECT c.periodo, c.canal, c.dimensao, c.item,
       c.valor AS valor_x59000, c.pecas, c.pecas_distintas AS artigos_vendidos,
       c.part_valor, c.part_pecas,
       row_number() OVER (PARTITION BY c.periodo, c.canal, c.dimensao ORDER BY c.valor DESC, c.item) AS ranking_valor,
       a.valor AS valor_x59000_aa, a.part_valor AS part_valor_aa,
       hm.gold.variacao(c.valor, a.valor) AS var_valor_aa,
       c.part_valor - a.part_valor AS dif_part_valor_aa
FROM atual c
LEFT JOIN atual a
  ON a.periodo = c.periodo AND a.canal = c.canal AND a.dimensao = c.dimensao AND a.item = c.item AND a.lado = 'aa'
WHERE c.lado = 'atual';
