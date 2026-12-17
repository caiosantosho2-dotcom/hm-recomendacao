-- =====================================================================
-- Gold · candidatos_semana: candidatas da opção A (decisão nº 20) + a lista C0 (régua).
-- Grão: semana × cliente × peça; uma coluna de posição por fonte (NULL = a fonte não trouxe a peça).
-- Só para quem comprou na semana avaliada (é quem entra no MAP@12). Tudo construído com semanas > w.
-- Rodadas: desenvolvimento = amostra (milesimos 100), semana 1; final = base inteira (1000), semanas 0–5;
-- fase 6: semanas 6–8 acrescentadas para treinar o O1 (decisão nº 40); a avaliação da fase 4 segue só com 0–5.
-- GRAVA (autorizado para a fase 4 em 17/12/2026).
-- =====================================================================
CREATE OR REPLACE TABLE hm.gold.candidatos_semana AS
WITH params AS (
  SELECT DATE'2020-09-22' AS data_fim, array(0, 1, 2, 3, 4, 5, 6, 7, 8) AS semanas, 's1' AS semente, 1000 AS milesimos,
         'base' AS escopo,   -- rodada de desenvolvimento: array(1), 100, 'amostra'
         26 AS c2_semanas, 12 AS c3_semanas, 10 AS c4_parceiros, 4 AS c4_semanas_pares, 4 AS c4_semanas_cliente,
         50 AS c1_k, 12 AS tamanho_lista
),
tx AS (
  SELECT t.customer_id, t.t_dat, t.article_id, t.quantidade, a.product_code,
         CAST(floor(datediff(p.data_fim, t.t_dat) / 7) AS INT) AS semana
  FROM hm.silver.transactions t
  JOIN hm.silver.articles a ON a.article_id = t.article_id
  CROSS JOIN params p
),
faixas AS (
  SELECT customer_id,
         CASE WHEN age IS NULL THEN 'geral' WHEN age < 25 THEN 'A1' WHEN age < 35 THEN 'A2'
              WHEN age < 45 THEN 'A3' WHEN age < 55 THEN 'A4' ELSE 'A5' END AS faixa
  FROM hm.silver.customers
),
refs AS (SELECT explode(p.semanas) AS w FROM params p),
compradores AS (
  SELECT DISTINCT r.w, t.customer_id, f.faixa
  FROM refs r JOIN tx t ON t.semana = r.w
  JOIN faixas f ON f.customer_id = t.customer_id
  CROSS JOIN params p
  WHERE pmod(xxhash64(concat(t.customer_id, ':', p.semente)), 1000) < p.milesimos
),
hist AS (
  -- histórico do comprador antes de w (maior janela: C2, 26 semanas)
  SELECT c.w, c.customer_id, h.article_id, h.product_code,
         min(h.semana) - c.w AS gap, sum(h.quantidade) AS unidades
  FROM compradores c CROSS JOIN params p
  JOIN tx h ON h.customer_id = c.customer_id AND h.semana BETWEEN c.w + 1 AND c.w + p.c2_semanas
  GROUP BY c.w, c.customer_id, h.article_id, h.product_code
),
pop AS (
  -- popularidade da semana anterior a w, base inteira
  SELECT r.w, t.article_id, sum(t.quantidade) AS unidades,
         row_number() OVER (PARTITION BY r.w ORDER BY sum(t.quantidade) DESC, t.article_id) AS posicao
  FROM refs r JOIN tx t ON t.semana = r.w + 1
  GROUP BY r.w, t.article_id
),
-- C0: as 12 mais vendidas, iguais para todos (régua)
c0 AS (
  SELECT c.w, c.customer_id, po.article_id, 'C0' AS fonte, po.posicao AS pos
  FROM compradores c CROSS JOIN params p JOIN pop po ON po.w = c.w AND po.posicao <= p.tamanho_lista
),
-- C2: recompra, mais recente primeiro, depois mais unidades
c2 AS (
  SELECT h.w, h.customer_id, h.article_id, 'C2' AS fonte,
         row_number() OVER (PARTITION BY h.w, h.customer_id ORDER BY h.gap, h.unidades DESC, h.article_id) AS pos
  FROM hist h CROSS JOIN params p WHERE h.gap <= p.c2_semanas
),
-- C3: todas as peças dos modelos comprados nas últimas 12 semanas, pela popularidade da semana anterior
c3 AS (
  SELECT m.w, m.customer_id, ar.article_id, 'C3' AS fonte,
         row_number() OVER (PARTITION BY m.w, m.customer_id
                            ORDER BY coalesce(po.unidades, 0) DESC, ar.article_id) AS pos
  FROM (SELECT DISTINCT h.w, h.customer_id, h.product_code FROM hist h CROSS JOIN params p
        WHERE h.gap <= p.c3_semanas) m
  JOIN hm.silver.articles ar ON ar.product_code = m.product_code
  LEFT JOIN pop po ON po.w = m.w AND po.article_id = ar.article_id
),
-- C4: parceiros (mesmo cliente-dia, 4 semanas antes de w) das peças do cliente das últimas 4 semanas
dia AS (
  SELECT DISTINCT r.w, t.customer_id, t.t_dat, t.article_id
  FROM refs r CROSS JOIN params p JOIN tx t ON t.semana BETWEEN r.w + 1 AND r.w + p.c4_semanas_pares
),
pares AS (
  SELECT x.w, x.article_id AS peca, y.article_id AS parceira, count(*) AS vezes
  FROM dia x JOIN dia y ON x.w = y.w AND x.customer_id = y.customer_id AND x.t_dat = y.t_dat
                       AND x.article_id <> y.article_id
  GROUP BY x.w, x.article_id, y.article_id
),
parceiros AS (
  SELECT w, peca, parceira, vezes,
         row_number() OVER (PARTITION BY w, peca ORDER BY vezes DESC, parceira) AS posicao
  FROM pares
),
c4 AS (
  SELECT h.w, h.customer_id, pa.parceira AS article_id, 'C4' AS fonte,
         row_number() OVER (PARTITION BY h.w, h.customer_id ORDER BY sum(pa.vezes) DESC, pa.parceira) AS pos
  FROM hist h CROSS JOIN params p
  JOIN parceiros pa ON pa.w = h.w AND pa.peca = h.article_id AND pa.posicao <= p.c4_parceiros
  WHERE h.gap <= p.c4_semanas_cliente
  GROUP BY h.w, h.customer_id, pa.parceira
),
-- C1: 50 mais vendidas da semana anterior na faixa etária (sem idade = lista geral)
pop_faixa AS (
  SELECT r.w, v.faixa, v.article_id,
         row_number() OVER (PARTITION BY r.w, v.faixa ORDER BY sum(v.quantidade) DESC, v.article_id) AS posicao
  FROM refs r
  JOIN (SELECT t.semana, f.faixa, t.article_id, t.quantidade FROM tx t JOIN faixas f ON f.customer_id = t.customer_id
        WHERE f.faixa <> 'geral'
        UNION ALL
        SELECT semana, 'geral', article_id, quantidade FROM tx) v ON v.semana = r.w + 1
  GROUP BY r.w, v.faixa, v.article_id
),
c1 AS (
  SELECT c.w, c.customer_id, pf.article_id, 'C1' AS fonte, pf.posicao AS pos
  FROM compradores c CROSS JOIN params p
  JOIN pop_faixa pf ON pf.w = c.w AND pf.faixa = c.faixa AND pf.posicao <= p.c1_k
),
todas AS (
  SELECT * FROM c0 UNION ALL SELECT * FROM c2 UNION ALL SELECT * FROM c3
  UNION ALL SELECT * FROM c4 UNION ALL SELECT * FROM c1
)
SELECT t.w AS semana, t.customer_id, t.article_id,
       max(CASE WHEN fonte = 'C0' THEN pos END) AS pos_c0,
       max(CASE WHEN fonte = 'C2' THEN pos END) AS pos_c2,
       max(CASE WHEN fonte = 'C3' THEN pos END) AS pos_c3,
       max(CASE WHEN fonte = 'C4' THEN pos END) AS pos_c4,
       max(CASE WHEN fonte = 'C1' THEN pos END) AS pos_c1,
       (SELECT escopo FROM params) AS escopo
FROM todas t
GROUP BY t.w, t.customer_id, t.article_id;
