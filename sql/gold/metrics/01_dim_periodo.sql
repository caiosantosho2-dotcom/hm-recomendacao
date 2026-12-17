-- =====================================================================
-- Gold do painel · dim_periodo: os períodos dos cartões e o mesmo período do ano anterior.
-- Grão: período. Semana 0 = 16–22/09/2020 (convenção do projeto, contada para trás).
-- Ano anterior = as mesmas semanas + 52 (364 dias: mesmo dia da semana).
-- GRAVA (autorizado para a fase 3 em 17/12/2026).
-- =====================================================================
CREATE OR REPLACE TABLE hm.gold.dim_periodo AS
WITH params AS (
  SELECT DATE'2020-09-22' AS data_fim, 52 AS semanas_aa, array(4, 13, 26, 52) AS periodos
),
p AS (
  SELECT explode(periodos) AS n, data_fim, semanas_aa FROM params
)
SELECT concat('ultimas_', n, 's') AS periodo,
       n AS semanas,
       0 AS semana_ini,
       n - 1 AS semana_fim,
       date_sub(data_fim, 7 * (n - 1) + 6) AS data_ini,
       data_fim AS data_fim,
       semanas_aa AS semana_ini_aa,
       n - 1 + semanas_aa AS semana_fim_aa,
       date_sub(data_fim, 7 * (n - 1 + semanas_aa) + 6) AS data_ini_aa,
       date_sub(data_fim, 7 * semanas_aa) AS data_fim_aa
FROM p;
