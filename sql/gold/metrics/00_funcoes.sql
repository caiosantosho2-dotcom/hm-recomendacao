-- =====================================================================
-- Gold do painel · funções de razão (a única conta com divisão da camada).
-- Divisão por zero (ou nulo) dá NULL. Resultado em fração (0–1), sem arredondar.
-- GRAVA (autorizado para a fase 3 em 17/12/2026). Um comando por chamada.
-- =====================================================================
CREATE OR REPLACE FUNCTION hm.gold.razao(parte DOUBLE, todo DOUBLE)
RETURNS DOUBLE
COMMENT 'parte / todo; NULL se todo = 0 ou nulo'
RETURN parte / NULLIF(todo, 0);

CREATE OR REPLACE FUNCTION hm.gold.variacao(atual DOUBLE, anterior DOUBLE)
RETURNS DOUBLE
COMMENT '(atual - anterior) / anterior; NULL se anterior = 0 ou nulo'
RETURN (atual - anterior) / NULLIF(anterior, 0);
