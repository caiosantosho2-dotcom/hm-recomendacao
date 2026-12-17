-- =====================================================================
-- Gold · listas_o1: as 12 peças do ordenador O1 (fase 6), na ordem do score do LightGBM.
-- Fonte: hm.gold.scores_o1 (notebooks/04_recomendacao/treinar_o1.py), semanas de teste 0, 2, 3, 4, 5.
-- Empate de score: article_id (mesma regra das outras listas). Toda semana tem ≥ 12 candidatas por cliente
-- (C0 traz 12 e C1 traz 50), então não há lista a completar.
-- Lida por sql/gold/04_avaliacao.sql junto com hm.gold.listas_semana.
-- GRAVA (autorizado para a fase 6 em 17/12/2026).
-- =====================================================================
CREATE OR REPLACE TABLE hm.gold.listas_o1 AS
WITH params AS (SELECT 12 AS tamanho_lista),
ordem AS (
  SELECT semana, customer_id, article_id,
         row_number() OVER (PARTITION BY semana, customer_id ORDER BY score DESC, article_id) AS posicao
  FROM hm.gold.scores_o1
)
SELECT o.semana, o.customer_id, 'O1' AS lista, o.article_id, o.posicao
FROM ordem o CROSS JOIN params p
WHERE o.posicao <= p.tamanho_lista;
