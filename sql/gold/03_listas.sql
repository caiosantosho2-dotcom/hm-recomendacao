-- =====================================================================
-- Gold · listas_semana: as 12 peças recomendadas por lista (MAP@12).
-- C0, C1, C2, C3, C4: as 12 primeiras de cada fonte, na ordem dela.
-- O0a: C2 → C3 → C4 → C1 (ordem do plano). O0b: C2 → C1 → C3 → C4.
-- Dentro de cada fonte, a posição da própria fonte. Peça repetida fica na primeira fonte em que aparece.
-- A variação de O0 é escolhida só na semana 1 (validação, decisão nº 23).
-- GRAVA (autorizado para a fase 4 em 17/12/2026).
-- =====================================================================
CREATE OR REPLACE TABLE hm.gold.listas_semana AS
WITH params AS (SELECT 12 AS tamanho_lista),
c AS (SELECT * FROM hm.gold.candidatos_semana),
fontes AS (
  SELECT semana, customer_id, article_id, 'C0' AS lista, pos_c0 AS posicao FROM c WHERE pos_c0 IS NOT NULL
  UNION ALL SELECT semana, customer_id, article_id, 'C1', pos_c1 FROM c WHERE pos_c1 IS NOT NULL
  UNION ALL SELECT semana, customer_id, article_id, 'C2', pos_c2 FROM c WHERE pos_c2 IS NOT NULL
  UNION ALL SELECT semana, customer_id, article_id, 'C3', pos_c3 FROM c WHERE pos_c3 IS NOT NULL
  UNION ALL SELECT semana, customer_id, article_id, 'C4', pos_c4 FROM c WHERE pos_c4 IS NOT NULL
),
ordem_o0 AS (
  SELECT semana, customer_id, article_id, 'O0a' AS lista,
         row_number() OVER (PARTITION BY semana, customer_id ORDER BY
           CASE WHEN pos_c2 IS NOT NULL THEN 1 WHEN pos_c3 IS NOT NULL THEN 2
                WHEN pos_c4 IS NOT NULL THEN 3 WHEN pos_c1 IS NOT NULL THEN 4 END,
           coalesce(pos_c2, pos_c3, pos_c4, pos_c1), article_id) AS posicao
  FROM c WHERE coalesce(pos_c2, pos_c3, pos_c4, pos_c1) IS NOT NULL
  UNION ALL
  SELECT semana, customer_id, article_id, 'O0b',
         row_number() OVER (PARTITION BY semana, customer_id ORDER BY
           CASE WHEN pos_c2 IS NOT NULL THEN 1 WHEN pos_c1 IS NOT NULL THEN 2
                WHEN pos_c3 IS NOT NULL THEN 3 WHEN pos_c4 IS NOT NULL THEN 4 END,
           coalesce(pos_c2, pos_c1, pos_c3, pos_c4), article_id)
  FROM c WHERE coalesce(pos_c2, pos_c3, pos_c4, pos_c1) IS NOT NULL
)
SELECT f.semana, f.customer_id, f.lista, f.article_id, f.posicao
FROM (SELECT * FROM fontes UNION ALL SELECT * FROM ordem_o0) f CROSS JOIN params p
WHERE f.posicao <= p.tamanho_lista;
