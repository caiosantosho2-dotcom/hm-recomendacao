-- =====================================================================
-- Gold · testes da fase 4 (rodar uma vez, no fim). Só lê.
-- =====================================================================

-- Teste 1: a fórmula do AP@12 (mesma de 04_avaliacao.sql) em casos com resposta conhecida.
-- A: compra {a}, a na posição 1                → 1
-- B: compra {b}, b na posição 2                → 1/2 = 0,5
-- C: compra {a, x}, a na posição 3, x fora     → (1/3) / 2 = 0,166667
-- D: compra {a, b}, nas posições 1 e 3         → (1/1 + 2/3) / 2 = 0,833333
-- E: compra {z}, nenhum acerto                 → 0
-- F: 13 peças compradas, acerto só na posição 1 → 1 / min(13, 12) = 0,083333
WITH lista AS (
  SELECT * FROM VALUES
    ('A', 'a', 1), ('A', 'b', 2), ('A', 'c', 3),
    ('B', 'a', 1), ('B', 'b', 2), ('B', 'c', 3),
    ('C', 'b', 1), ('C', 'c', 2), ('C', 'a', 3),
    ('D', 'a', 1), ('D', 'c', 2), ('D', 'b', 3),
    ('E', 'a', 1), ('E', 'b', 2),
    ('F', 'p1', 1), ('F', 'q', 2)
  AS t(caso, peca, posicao)
),
rot AS (
  SELECT * FROM VALUES ('A', 'a'), ('B', 'b'), ('C', 'a'), ('C', 'x'), ('D', 'a'), ('D', 'b'), ('E', 'z')
  AS t(caso, peca)
  UNION ALL SELECT 'F', concat('p', CAST(n AS STRING)) FROM (SELECT explode(sequence(1, 13)) AS n)
),
n_rot AS (SELECT caso, count(*) AS n FROM rot GROUP BY caso),
marcadas AS (
  SELECT l.caso, l.posicao, CASE WHEN r.peca IS NOT NULL THEN 1 ELSE 0 END AS acerto
  FROM lista l LEFT JOIN rot r ON r.caso = l.caso AND r.peca = l.peca
),
precisao AS (SELECT *, sum(acerto) OVER (PARTITION BY caso ORDER BY posicao) AS acertos_ate_k FROM marcadas),
ap AS (
  SELECT p.caso, sum(CASE WHEN acerto = 1 THEN acertos_ate_k / posicao ELSE 0 END) / least(max(n.n), 12) AS ap12
  FROM precisao p JOIN n_rot n ON n.caso = p.caso GROUP BY p.caso
),
esperado AS (
  -- em DOUBLE: 1.0 / 6 seria DECIMAL com 6 casas e falharia a tolerância de 1e-9
  SELECT caso, CAST(num AS DOUBLE) / den AS esperado FROM VALUES
    ('A', 1, 1), ('B', 1, 2), ('C', 1, 6), ('D', 5, 6), ('E', 0, 1), ('F', 1, 12)
  AS t(caso, num, den)
)
SELECT e.caso, round(a.ap12, 6) AS obtido, round(e.esperado, 6) AS esperado,
       CASE WHEN abs(a.ap12 - e.esperado) < 1e-9 THEN 'ok' ELSE 'FALHOU' END AS status
FROM esperado e JOIN ap a ON a.caso = e.caso
ORDER BY e.caso;

-- Teste 2: vazamento. Nenhuma candidata pode depender da própria semana avaliada.
-- C2: toda peça de recompra precisa ter compra do cliente em w+1..w+26. Esperado: 0 linhas sem.
-- C0: a primeira da lista C0 de cada semana precisa ser a mais vendida da semana w+1. Esperado: 6 semanas, 0 diferentes.
WITH tx AS (
  SELECT customer_id, article_id, quantidade, CAST(floor(datediff(DATE'2020-09-22', t_dat) / 7) AS INT) AS semana
  FROM hm.silver.transactions
),
c2 AS (SELECT semana, customer_id, article_id FROM hm.gold.candidatos_semana WHERE pos_c2 IS NOT NULL),
c2_sem_passado AS (
  SELECT count(*) AS n FROM c2 c LEFT ANTI JOIN tx t
    ON t.customer_id = c.customer_id AND t.article_id = c.article_id AND t.semana BETWEEN c.semana + 1 AND c.semana + 26
),
mais_vendida AS (
  -- mesmo desempate da C0: mais unidades, depois menor article_id
  SELECT semana - 1 AS w, article_id AS top
  FROM (SELECT semana, article_id,
               row_number() OVER (PARTITION BY semana ORDER BY sum(quantidade) DESC, article_id) AS pos
        FROM tx WHERE semana BETWEEN 1 AND 6 GROUP BY semana, article_id)
  WHERE pos = 1
),
c0_top AS (SELECT DISTINCT semana, article_id FROM hm.gold.candidatos_semana WHERE pos_c0 = 1)
SELECT (SELECT n FROM c2_sem_passado) AS c2_sem_compra_anterior,
       count(*) AS semanas_c0, count_if(c.article_id <> m.top) AS c0_diferente_da_mais_vendida
FROM c0_top c JOIN mais_vendida m ON m.w = c.semana;

-- Teste 3: MAP@12 por outro caminho (arrays e funções de ordem superior, sem janela),
-- comparado com hm.gold.avaliacao (escopo base, corte total). Esperado: diferença < 1e-9 em tudo.
WITH rot AS (
  SELECT semana, customer_id, collect_set(article_id) AS compradas
  FROM hm.gold.rotulos_semana GROUP BY semana, customer_id
),
listas AS (
  SELECT semana, customer_id, lista,
         transform(array_sort(collect_list(struct(posicao, article_id))), x -> x.article_id) AS recomendadas
  FROM hm.gold.listas_semana WHERE lista IN ('C0', 'O0a') GROUP BY semana, customer_id, lista
),
ap AS (
  SELECT r.semana, l2.lista, r.customer_id,
         CASE WHEN l.recomendadas IS NULL THEN 0D ELSE
           aggregate(sequence(1, size(l.recomendadas)), 0D,
             (acc, k) -> acc + IF(array_contains(r.compradas, l.recomendadas[k - 1]),
                                  size(filter(slice(l.recomendadas, 1, k), x -> array_contains(r.compradas, x))) / k, 0D))
           / least(size(r.compradas), 12) END AS ap12
  FROM rot r CROSS JOIN (SELECT explode(array('C0', 'O0a')) AS lista) l2
  LEFT JOIN listas l ON l.semana = r.semana AND l.customer_id = r.customer_id AND l.lista = l2.lista
),
outro_caminho AS (SELECT semana, lista, avg(ap12) AS map12 FROM ap GROUP BY semana, lista)
SELECT o.semana, o.lista, round(o.map12, 6) AS outro_caminho, round(a.map12, 6) AS avaliacao,
       abs(o.map12 - a.map12) AS diferenca
FROM outro_caminho o
JOIN hm.gold.avaliacao a ON a.escopo = 'base' AND a.corte = 'total' AND a.semana = o.semana AND a.lista = o.lista
ORDER BY o.semana, o.lista;
