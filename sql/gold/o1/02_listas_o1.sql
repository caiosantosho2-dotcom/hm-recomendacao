-- =====================================================================
-- Gold · listas_o1: as 12 peças do ordenador O1 (fase 6), na ordem do score do LightGBM, e a lista híbrida O1h.
-- Fonte: hm.gold.scores_o1 (notebooks/04_recomendacao/treinar_o1.py), semanas de teste 0, 2, 3, 4, 5.
-- Empate de score: article_id (mesma regra das outras listas). Toda semana tem ≥ 12 candidatas por cliente
-- (C0 traz 12 e C1 traz 50), então não há lista a completar.
-- O1h (decisão nº 45): cliente sem nenhuma compra nas 26 semanas antes da semana (cli_dias_26s vazio, a mesma
-- janela da decisão nº 24, só com histórico) recebe a lista O0a de hm.gold.listas_semana; os demais, a O1.
-- Lida por sql/gold/04_avaliacao.sql junto com hm.gold.listas_semana.
-- GRAVA (autorizado para a fase 6 em 17/12/2026).
-- =====================================================================
CREATE OR REPLACE TABLE hm.gold.listas_o1 AS
WITH params AS (SELECT 12 AS tamanho_lista),
ordem AS (
  SELECT semana, customer_id, article_id,
         row_number() OVER (PARTITION BY semana, customer_id ORDER BY score DESC, article_id) AS posicao
  FROM hm.gold.scores_o1
),
o1 AS (
  SELECT o.semana, o.customer_id, 'O1' AS lista, o.article_id, o.posicao
  FROM ordem o CROSS JOIN params p
  WHERE o.posicao <= p.tamanho_lista
),
novos AS (
  SELECT semana, customer_id
  FROM hm.gold.features_semana
  WHERE semana IN (SELECT DISTINCT semana FROM hm.gold.scores_o1)
  GROUP BY semana, customer_id
  HAVING count(cli_dias_26s) = 0
)
SELECT * FROM o1
UNION ALL
SELECT o.semana, o.customer_id, 'O1h' AS lista, o.article_id, o.posicao
FROM o1 o LEFT ANTI JOIN novos n ON n.semana = o.semana AND n.customer_id = o.customer_id
UNION ALL
SELECT l.semana, l.customer_id, 'O1h' AS lista, l.article_id, l.posicao
FROM hm.gold.listas_semana l JOIN novos n ON n.semana = l.semana AND n.customer_id = l.customer_id
WHERE l.lista = 'O0a';
