-- E8 · Conjunto: cobertura e candidatas da união das fontes, acrescentando uma a uma.
-- Configuração PROVISÓRIA (a escolha final é da Parada 3):
--   1 C2 recompra, N = n_c2 semanas (rodada 1: 12; rodada 2: 26)
--   2 C3 outra cor dos modelos comprados, N = n_c3 = 12
--   3 C4 10 parceiros por peça, pares de 4 semanas, peças do cliente das últimas 4 semanas
--   4 C1 50 mais vendidas da semana anterior na faixa etária (jogo A; sem idade = lista geral)
--   5 C5 12 mais vendidas da semana anterior em cada seção comprada nas últimas 12 semanas
-- Base inteira para popularidade e pares; clientes da amostra. Só lê.
WITH params AS (
  SELECT DATE'2020-09-22' AS data_fim, 6 AS ref_min, 13 AS ref_max, 's1' AS semente, 100 AS milesimos,
         26 AS n_c2, 12 AS n_c3, 10 AS m_c4, 4 AS pares_c4, 4 AS cliente_c4, 50 AS k_c1, 12 AS k_c5, 12 AS n_c5
),
tx AS (
  SELECT t.customer_id, t.t_dat, t.article_id, t.quantidade, a.product_code, a.section_no,
         CASE WHEN c.age IS NULL THEN 'geral' WHEN c.age < 25 THEN 'A1' WHEN c.age < 35 THEN 'A2'
              WHEN c.age < 45 THEN 'A3' WHEN c.age < 55 THEN 'A4' ELSE 'A5' END AS faixa,
         CAST(floor(datediff(p.data_fim, t.t_dat) / 7) AS INT) AS semana,
         pmod(xxhash64(concat(t.customer_id, ':', p.semente)), 1000) < p.milesimos AS na_amostra
  FROM hm.silver.transactions t
  JOIN hm.silver.articles a ON a.article_id = t.article_id
  JOIN hm.silver.customers c ON c.customer_id = t.customer_id
  CROSS JOIN params p
  WHERE floor(datediff(p.data_fim, t.t_dat) / 7) BETWEEN p.ref_min AND p.ref_max + 26   -- maior janela usada: 26 semanas
),
refs AS (SELECT explode(sequence(p.ref_min, p.ref_max)) AS w FROM params p),
amostra AS (SELECT * FROM tx WHERE na_amostra),
compradores AS (
  SELECT DISTINCT a.customer_id, a.semana AS w, first_value(a.faixa) OVER (PARTITION BY a.customer_id) AS faixa
  FROM amostra a CROSS JOIN params p WHERE a.semana BETWEEN p.ref_min AND p.ref_max
),
alvo AS (
  SELECT DISTINCT a.customer_id, a.article_id, a.semana AS w
  FROM amostra a CROSS JOIN params p WHERE a.semana BETWEEN p.ref_min AND p.ref_max
),
hist AS (
  SELECT c.w, c.customer_id, h.article_id, h.product_code, h.section_no, min(h.semana) - c.w AS gap
  FROM compradores c JOIN amostra h ON h.customer_id = c.customer_id AND h.semana > c.w
  GROUP BY c.w, c.customer_id, h.article_id, h.product_code, h.section_no
),
-- fonte 1: C2
c2 AS (
  SELECT h.w, h.customer_id, h.article_id, 1 AS ordem FROM hist h CROSS JOIN params p WHERE h.gap <= p.n_c2
),
-- fonte 2: C3
c3 AS (
  SELECT DISTINCT h.w, h.customer_id, ar.article_id, 2 AS ordem
  FROM hist h CROSS JOIN params p JOIN hm.silver.articles ar ON ar.product_code = h.product_code
  WHERE h.gap <= p.n_c3
),
-- fonte 3: C4
dia AS (
  SELECT DISTINCT t.customer_id, t.t_dat, t.article_id, t.semana FROM tx t CROSS JOIN params p
  WHERE t.semana BETWEEN p.ref_min + 1 AND p.ref_max + p.pares_c4
),
pares_semana AS (
  SELECT x.semana, x.article_id AS peca, y.article_id AS parceira, count(*) AS vezes
  FROM dia x JOIN dia y ON x.customer_id = y.customer_id AND x.t_dat = y.t_dat AND x.article_id <> y.article_id
  GROUP BY x.semana, x.article_id, y.article_id
),
parceiros AS (
  SELECT r.w, ps.peca, ps.parceira,
         row_number() OVER (PARTITION BY r.w, ps.peca ORDER BY sum(ps.vezes) DESC, ps.parceira) AS posicao
  FROM refs r CROSS JOIN params p
  JOIN pares_semana ps ON ps.semana BETWEEN r.w + 1 AND r.w + p.pares_c4
  GROUP BY r.w, ps.peca, ps.parceira
),
c4 AS (
  SELECT DISTINCT h.w, h.customer_id, pa.parceira AS article_id, 3 AS ordem
  FROM hist h CROSS JOIN params p
  JOIN parceiros pa ON pa.w = h.w AND pa.peca = h.article_id AND pa.posicao <= p.m_c4
  WHERE h.gap <= p.cliente_c4
),
-- fonte 4: C1
pop_faixa AS (
  SELECT r.w, v.faixa, v.article_id,
         row_number() OVER (PARTITION BY r.w, v.faixa ORDER BY sum(v.quantidade) DESC, v.article_id) AS posicao
  FROM refs r
  JOIN (SELECT semana, faixa, article_id, quantidade FROM tx WHERE faixa <> 'geral'
        UNION ALL SELECT semana, 'geral', article_id, quantidade FROM tx) v ON v.semana = r.w + 1
  GROUP BY r.w, v.faixa, v.article_id
),
c1 AS (
  SELECT c.w, c.customer_id, pf.article_id, 4 AS ordem
  FROM compradores c CROSS JOIN params p
  JOIN pop_faixa pf ON pf.w = c.w AND pf.faixa = c.faixa AND pf.posicao <= p.k_c1
),
-- fonte 5: C5
pop_secao AS (
  SELECT r.w, t.section_no, t.article_id,
         row_number() OVER (PARTITION BY r.w, t.section_no ORDER BY sum(t.quantidade) DESC, t.article_id) AS posicao
  FROM refs r JOIN tx t ON t.semana = r.w + 1
  GROUP BY r.w, t.section_no, t.article_id
),
c5 AS (
  SELECT DISTINCT h.w, h.customer_id, ps.article_id, 5 AS ordem
  FROM hist h CROSS JOIN params p
  JOIN pop_secao ps ON ps.w = h.w AND ps.section_no = h.section_no AND ps.posicao <= p.k_c5
  WHERE h.gap <= p.n_c5
),
todas AS (
  SELECT w, customer_id, article_id, min(ordem) AS ordem
  FROM (SELECT * FROM c2 UNION ALL SELECT * FROM c3 UNION ALL SELECT * FROM c4
        UNION ALL SELECT * FROM c1 UNION ALL SELECT * FROM c5)
  GROUP BY w, customer_id, article_id
),
passos AS (SELECT explode(sequence(1, 5)) AS i),
cobertura AS (
  SELECT al.w, s.i, 100 * avg(CASE WHEN t.ordem <= s.i THEN 1 ELSE 0 END) AS cob
  FROM alvo al CROSS JOIN passos s
  LEFT JOIN todas t ON t.w = al.w AND t.customer_id = al.customer_id AND t.article_id = al.article_id
  GROUP BY al.w, s.i
),
n_cand AS (
  SELECT c.w, c.customer_id, s.i, count(t.article_id) AS cand
  FROM compradores c CROSS JOIN passos s
  LEFT JOIN todas t ON t.w = c.w AND t.customer_id = c.customer_id AND t.ordem <= s.i
  GROUP BY c.w, c.customer_id, s.i
),
resumo_cand AS (
  SELECT i, percentile(cand, array(0.5, 0.9)) AS cand_mediana_p90, round(avg(cand), 1) AS cand_media
  FROM n_cand GROUP BY i
)
SELECT c.i AS ate_a_fonte,
       CASE c.i WHEN 1 THEN 'C2' WHEN 2 THEN '+C3' WHEN 3 THEN '+C4' WHEN 4 THEN '+C1' ELSE '+C5' END AS fonte,
       round(avg(c.cob), 2) AS cob_media, round(min(c.cob), 2) AS cob_min, round(max(c.cob), 2) AS cob_max,
       r.cand_mediana_p90, r.cand_media
FROM cobertura c JOIN resumo_cand r ON r.i = c.i
GROUP BY c.i, r.cand_mediana_p90, r.cand_media
ORDER BY c.i;
