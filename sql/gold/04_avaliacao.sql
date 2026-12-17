-- =====================================================================
-- Gold · avaliação das listas (MAP@12 como na competição).
-- AP@12 do cliente = soma, nas posições k com acerto, de (acertos até k / k), dividida por min(peças compradas, 12).
-- MAP@12 = média do AP@12 entre os clientes que compraram na semana (lista vazia = AP 0).
-- Universo: clientes de rotulos_semana no escopo (amostra ou base inteira) e nas semanas da rodada.
-- Fase 6: as listas O1 e O1h (hm.gold.listas_o1) entram pela mesma conta, só nas semanas de teste 0, 2, 3, 4, 5.
-- GRAVA (autorizado para a fase 4 em 17/12/2026; O1 na fase 6).
-- =====================================================================

-- Passo 1: AP@12, acerto e cobertura por cliente, semana e lista (rodada atual).
CREATE OR REPLACE TABLE hm.gold.ap_cliente AS
WITH params AS (
  SELECT array(0, 1, 2, 3, 4, 5) AS semanas, 's1' AS semente, 1000 AS milesimos, 'base' AS escopo, 12 AS tamanho_lista,
         array(0, 2, 3, 4, 5) AS semanas_o1
  -- rodada de desenvolvimento: array(1), 100, 'amostra'
),
rot AS (
  SELECT r.* FROM hm.gold.rotulos_semana r CROSS JOIN params p
  WHERE array_contains(p.semanas, r.semana)
    AND pmod(xxhash64(concat(r.customer_id, ':', p.semente)), 1000) < p.milesimos
),
clientes AS (
  SELECT semana, customer_id, count(*) AS n_rotulos, max(tipo_cliente) AS tipo_cliente, max(canal) AS canal
  FROM rot GROUP BY semana, customer_id
),
cobertura AS (
  SELECT r.semana, r.customer_id,
         count_if(coalesce(c.pos_c2, c.pos_c3, c.pos_c4, c.pos_c1) IS NOT NULL) AS n_cobertos_a
  FROM rot r LEFT JOIN hm.gold.candidatos_semana c
    ON c.semana = r.semana AND c.customer_id = r.customer_id AND c.article_id = r.article_id
  GROUP BY r.semana, r.customer_id
),
marcadas AS (
  SELECT l.semana, l.customer_id, l.lista, l.posicao,
         CASE WHEN r.article_id IS NOT NULL THEN 1 ELSE 0 END AS acerto
  FROM (SELECT semana, customer_id, lista, article_id, posicao FROM hm.gold.listas_semana
        UNION ALL SELECT semana, customer_id, lista, article_id, posicao FROM hm.gold.listas_o1) l
  LEFT JOIN rot r ON r.semana = l.semana AND r.customer_id = l.customer_id AND r.article_id = l.article_id
),
precisao AS (
  SELECT *, sum(acerto) OVER (PARTITION BY semana, customer_id, lista ORDER BY posicao) AS acertos_ate_k
  FROM marcadas
),
por_lista AS (
  SELECT semana, customer_id, lista,
         sum(CASE WHEN acerto = 1 THEN acertos_ate_k / posicao ELSE 0 END) AS soma_precisao,
         sum(acerto) AS acertos
  FROM precisao GROUP BY semana, customer_id, lista
),
listas AS (SELECT explode(array('C0', 'C1', 'C2', 'C3', 'C4', 'O0a', 'O0b', 'O1', 'O1h')) AS lista)
SELECT c.semana, c.customer_id, l.lista, c.tipo_cliente, c.canal, c.n_rotulos, cb.n_cobertos_a,
       coalesce(pl.soma_precisao, 0) / least(c.n_rotulos, p.tamanho_lista) AS ap12,
       CASE WHEN coalesce(pl.acertos, 0) > 0 THEN 1 ELSE 0 END AS acertou,
       p.escopo
FROM clientes c CROSS JOIN listas l CROSS JOIN params p
JOIN cobertura cb ON cb.semana = c.semana AND cb.customer_id = c.customer_id
LEFT JOIN por_lista pl ON pl.semana = c.semana AND pl.customer_id = c.customer_id AND pl.lista = l.lista
WHERE l.lista NOT IN ('O1', 'O1h') OR array_contains(p.semanas_o1, c.semana);

-- Passo 2: resumo por semana, lista e corte. Guarda as duas rodadas (amostra e base) lado a lado.
CREATE TABLE IF NOT EXISTS hm.gold.avaliacao (
  escopo STRING, semana INT, lista STRING, corte STRING,
  clientes BIGINT, map12 DOUBLE, taxa_acerto DOUBLE, cobertura_a DOUBLE
);

DELETE FROM hm.gold.avaliacao WHERE escopo = (SELECT max(escopo) FROM hm.gold.ap_cliente);

INSERT INTO hm.gold.avaliacao
SELECT escopo, semana, lista, corte,
       count(*) AS clientes,
       avg(ap12) AS map12,
       100 * avg(acertou) AS taxa_acerto,
       100 * sum(n_cobertos_a) / sum(n_rotulos) AS cobertura_a
FROM (
  SELECT *, 'total' AS corte FROM hm.gold.ap_cliente
  UNION ALL SELECT *, tipo_cliente FROM hm.gold.ap_cliente
  UNION ALL SELECT *, canal FROM hm.gold.ap_cliente
)
GROUP BY escopo, semana, lista, corte;
