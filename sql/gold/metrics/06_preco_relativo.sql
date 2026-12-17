-- =====================================================================
-- Gold do painel · preco_relativo (aba 3, preço e remarcação).
-- Grão: semana (0–103) × canal ('todos', 'canal 1', 'canal 2') × dimensão ('total', 'grupo', 'linha') × item.
-- Abaixo do preço cheio = preco_x59000 <= 0,90 × preço cheio da peça (hm.gold.preco_referencia_peca, nº 32).
-- desconto_medio_abaixo = 1 − valor vendido abaixo / o mesmo volume ao preço cheio.
-- Aditivas: valor, valor abaixo, peças, peças abaixo. Frações recalculam em cada recorte.
-- GRAVA (autorizado para a fase 3 em 17/12/2026).
-- =====================================================================
CREATE OR REPLACE TABLE hm.gold.preco_relativo AS
WITH params AS (
  SELECT DATE'2020-09-22' AS data_fim, 103 AS ultima_semana, 0.90D AS limiar_abaixo
),
tx AS (
  SELECT CAST(datediff(p.data_fim, t.t_dat) DIV 7 AS INT) AS semana,
         concat('canal ', t.sales_channel_id) AS canal,
         t.article_id, t.quantidade,
         CAST(t.preco_x59000 AS DECIMAL(38, 0)) * t.quantidade AS valor,
         CAST(r.preco_cheio_x59000 * t.quantidade AS DECIMAL(38, 6)) AS valor_cheio,
         t.preco_x59000 <= p.limiar_abaixo * r.preco_cheio_x59000 AS abaixo
  FROM hm.silver.transactions t
  JOIN hm.gold.preco_referencia_peca r ON r.article_id = t.article_id
  CROSS JOIN params p
  WHERE datediff(p.data_fim, t.t_dat) DIV 7 <= p.ultima_semana
),
por_peca AS (
  SELECT semana, coalesce(canal, 'todos') AS canal, article_id,
         sum(valor) AS valor, sum(quantidade) AS pecas,
         sum(CASE WHEN abaixo THEN valor ELSE 0 END) AS valor_abaixo,
         sum(CASE WHEN abaixo THEN quantidade ELSE 0 END) AS pecas_abaixo,
         sum(CASE WHEN abaixo THEN valor_cheio ELSE 0 END) AS valor_cheio_abaixo
  FROM tx
  GROUP BY GROUPING SETS ((semana, canal, article_id), (semana, article_id))
),
por_item AS (
  SELECT pp.semana, pp.canal, s.dimensao, s.item,
         sum(pp.valor) AS valor, sum(pp.pecas) AS pecas,
         sum(pp.valor_abaixo) AS valor_abaixo, sum(pp.pecas_abaixo) AS pecas_abaixo,
         sum(pp.valor_cheio_abaixo) AS valor_cheio_abaixo
  FROM por_peca pp
  JOIN hm.silver.articles a ON a.article_id = pp.article_id
  LATERAL VIEW stack(3,
    'total', 'total',
    'grupo', a.index_group_name,
    'linha', a.garment_group_name) s AS dimensao, item
  GROUP BY pp.semana, pp.canal, s.dimensao, s.item
)
SELECT i.semana,
       date_sub(p.data_fim, 7 * i.semana + 6) AS data_ini,
       date_sub(p.data_fim, 7 * i.semana) AS data_fim,
       i.canal, i.dimensao, i.item,
       i.valor AS valor_x59000, i.valor_abaixo AS valor_x59000_abaixo,
       i.pecas, i.pecas_abaixo,
       hm.gold.razao(i.valor_abaixo, i.valor) AS part_valor_abaixo,
       hm.gold.razao(i.pecas_abaixo, i.pecas) AS part_pecas_abaixo,
       1 - hm.gold.razao(i.valor_abaixo, i.valor_cheio_abaixo) AS desconto_medio_abaixo
FROM por_item i CROSS JOIN params p;
