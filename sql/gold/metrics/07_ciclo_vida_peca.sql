-- =====================================================================
-- Gold do painel · ciclo_vida_peca (aba 2, como a venda de uma peça se distribui na vida dela).
-- Grão: semana de vida (0–25) × dimensão ('total', 'grupo') × item.
-- Semana de vida = (data da venda − 1ª venda da peça) DIV 7 (decisão nº 33).
-- Entram só peças com 1ª venda depois das 8 primeiras semanas da base (não confunde peça antiga com nova)
-- e com as 26 semanas de vida inteiras dentro da base (1ª venda até 25/03/2020).
-- part_valor_vida = valor da semana / valor das 26 semanas do mesmo grupo de peças.
-- GRAVA (autorizado para a fase 3 em 17/12/2026).
-- =====================================================================
CREATE OR REPLACE TABLE hm.gold.ciclo_vida_peca AS
WITH params AS (
  SELECT DATE'2020-09-22' AS data_fim, 26 AS semanas_vida, 0.90D AS limiar_abaixo
),
elegiveis AS (
  SELECT r.article_id, r.data_primeira_venda, r.preco_cheio_x59000
  FROM hm.gold.preco_referencia_peca r CROSS JOIN params p
  WHERE NOT r.vendia_no_inicio_base
    AND datediff(p.data_fim, r.data_primeira_venda) >= 7 * p.semanas_vida - 1
),
tx AS (
  SELECT e.article_id,
         datediff(t.t_dat, e.data_primeira_venda) DIV 7 AS semana_vida,
         t.quantidade,
         CAST(t.preco_x59000 AS DECIMAL(38, 0)) * t.quantidade AS valor,
         t.preco_x59000 <= p.limiar_abaixo * e.preco_cheio_x59000 AS abaixo
  FROM hm.silver.transactions t
  JOIN elegiveis e ON e.article_id = t.article_id
  CROSS JOIN params p
  WHERE datediff(t.t_dat, e.data_primeira_venda) DIV 7 < p.semanas_vida
),
marcado AS (
  SELECT s.dimensao, s.item, t.*
  FROM tx t
  JOIN hm.silver.articles a ON a.article_id = t.article_id
  LATERAL VIEW stack(2, 'total', 'total', 'grupo', a.index_group_name) s AS dimensao, item
),
semanas AS (
  SELECT dimensao, item, semana_vida,
         sum(valor) AS valor, sum(quantidade) AS pecas,
         sum(CASE WHEN abaixo THEN quantidade ELSE 0 END) AS pecas_abaixo,
         count(DISTINCT article_id) AS artigos_com_venda
  FROM marcado GROUP BY dimensao, item, semana_vida
),
grupo AS (
  SELECT s.dimensao, s.item, count(*) AS artigos_lancados
  FROM elegiveis e
  JOIN hm.silver.articles a ON a.article_id = e.article_id
  LATERAL VIEW stack(2, 'total', 'total', 'grupo', a.index_group_name) s AS dimensao, item
  GROUP BY s.dimensao, s.item
),
vida AS (
  SELECT dimensao, item, sum(valor) AS valor_vida FROM semanas GROUP BY dimensao, item
)
SELECT s.semana_vida, s.dimensao, s.item, g.artigos_lancados, s.artigos_com_venda,
       s.valor AS valor_x59000, s.pecas, s.pecas_abaixo,
       hm.gold.razao(s.artigos_com_venda, g.artigos_lancados) AS part_artigos_com_venda,
       hm.gold.razao(s.valor, v.valor_vida) AS part_valor_vida,
       hm.gold.razao(sum(s.valor) OVER (PARTITION BY s.dimensao, s.item ORDER BY s.semana_vida), v.valor_vida)
         AS part_valor_vida_acum,
       hm.gold.razao(s.pecas_abaixo, s.pecas) AS part_pecas_abaixo
FROM semanas s
JOIN grupo g ON g.dimensao = s.dimensao AND g.item = s.item
JOIN vida v ON v.dimensao = s.dimensao AND v.item = s.item;
