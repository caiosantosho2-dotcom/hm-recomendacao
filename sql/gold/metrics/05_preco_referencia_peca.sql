-- =====================================================================
-- Gold do painel · preco_referencia_peca: o "preço cheio" de cada peça, definido uma vez (decisão nº 32).
-- Grão: peça. Preço cheio = mediana de preco_x59000, ponderada pelas peças vendidas, nos 28 primeiros
-- dias de venda da peça (os dois canais juntos). Lida por preco_relativo e ciclo_vida_peca.
-- Limitação: peça que já vendia antes do início da base (20/09/2018) tem a referência medida no meio da vida.
-- GRAVA (autorizado para a fase 3 em 17/12/2026).
-- =====================================================================
CREATE OR REPLACE TABLE hm.gold.preco_referencia_peca AS
WITH params AS (
  SELECT 28 AS preco_ref_dias, DATE'2018-09-20' AS data_inicio_base, 56 AS folga_dias
),
primeira AS (
  SELECT article_id, min(t_dat) AS data_primeira_venda
  FROM hm.silver.transactions GROUP BY article_id
)
SELECT t.article_id,
       f.data_primeira_venda,
       datediff(f.data_primeira_venda, p.data_inicio_base) < p.folga_dias AS vendia_no_inicio_base,
       CAST(percentile(t.preco_x59000, 0.5, t.quantidade) AS DOUBLE) AS preco_cheio_x59000,
       sum(t.quantidade) AS pecas_janela_ref
FROM hm.silver.transactions t
JOIN primeira f ON f.article_id = t.article_id
CROSS JOIN params p
WHERE t.t_dat < date_add(f.data_primeira_venda, p.preco_ref_dias)
GROUP BY t.article_id, f.data_primeira_venda, p.data_inicio_base, p.folga_dias;
