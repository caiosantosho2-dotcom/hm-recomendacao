-- =====================================================================
-- Gold · features_semana: variáveis do ordenador O1 (fase 6, decisões nº 40 a 44).
-- Grão: semana × cliente × peça candidata (as linhas de hm.gold.candidatos_semana).
-- Regra de vazamento: toda variável usa só semanas > w (antes da semana avaliada). Só o rótulo usa a semana w.
-- Linhas gravadas: base inteira nas semanas de teste (0, 2, 3, 4, 5); amostra s1 de 10% nas demais (1, 6, 7, 8),
-- que só servem de treino ou validação (decisão nº 41). `na_amostra` marca os clientes da amostra em todas.
-- GRAVA (autorizado para a fase 6 em 17/12/2026).
-- =====================================================================
CREATE OR REPLACE TABLE hm.gold.features_semana AS
WITH params AS (
  SELECT DATE'2020-09-22' AS data_fim, array(0, 2, 3, 4, 5) AS semanas_base, 's1' AS semente, 100 AS milesimos_amostra
),
tx AS (
  SELECT t.customer_id, t.article_id, t.quantidade, t.sales_channel_id, t.t_dat, t.preco_x59000,
         a.product_code, a.index_group_no, a.garment_group_no,
         CAST(datediff(p.data_fim, t.t_dat) DIV 7 AS INT) AS semana
  FROM hm.silver.transactions t
  JOIN hm.silver.articles a ON a.article_id = t.article_id
  CROSS JOIN params p
),
cand AS (
  SELECT c.*, pmod(xxhash64(concat(c.customer_id, ':', p.semente)), 1000) < p.milesimos_amostra AS na_amostra
  FROM hm.gold.candidatos_semana c CROSS JOIN params p
  WHERE array_contains(p.semanas_base, c.semana)
     OR pmod(xxhash64(concat(c.customer_id, ':', p.semente)), 1000) < p.milesimos_amostra
),
refs AS (SELECT DISTINCT semana AS w FROM cand),
clientes AS (SELECT DISTINCT semana AS w, customer_id FROM cand),
-- cliente × peça, 26 semanas antes de w
cli_peca AS (
  SELECT c.w, c.customer_id, t.article_id,
         sum(CASE WHEN t.semana <= c.w + 4 THEN t.quantidade ELSE 0 END) AS cli_peca_4s,
         sum(CASE WHEN t.semana <= c.w + 12 THEN t.quantidade ELSE 0 END) AS cli_peca_12s,
         sum(t.quantidade) AS cli_peca_26s,
         min(t.semana) - c.w AS cli_peca_semanas_desde
  FROM clientes c JOIN tx t ON t.customer_id = c.customer_id AND t.semana BETWEEN c.w + 1 AND c.w + 26
  GROUP BY c.w, c.customer_id, t.article_id
),
-- cliente × modelo (product_code), 26 semanas
cli_modelo AS (
  SELECT c.w, c.customer_id, t.product_code, sum(t.quantidade) AS cli_modelo_26s
  FROM clientes c JOIN tx t ON t.customer_id = c.customer_id AND t.semana BETWEEN c.w + 1 AND c.w + 26
  GROUP BY c.w, c.customer_id, t.product_code
),
-- cliente, 26 semanas: atividade, canal e onde compra
cli AS (
  SELECT c.w, c.customer_id,
         count(DISTINCT t.t_dat) AS cli_dias_26s,
         sum(t.quantidade) AS cli_pecas_26s,
         min(t.semana) - c.w AS cli_semanas_desde,
         hm.gold.razao(sum(CASE WHEN t.sales_channel_id = 2 THEN t.quantidade ELSE 0 END), sum(t.quantidade)) AS cli_part_online
  FROM clientes c JOIN tx t ON t.customer_id = c.customer_id AND t.semana BETWEEN c.w + 1 AND c.w + 26
  GROUP BY c.w, c.customer_id
),
cli_grupo AS (
  SELECT c.w, c.customer_id, t.index_group_no, sum(t.quantidade) AS pecas
  FROM clientes c JOIN tx t ON t.customer_id = c.customer_id AND t.semana BETWEEN c.w + 1 AND c.w + 26
  GROUP BY c.w, c.customer_id, t.index_group_no
),
cli_linha AS (
  SELECT c.w, c.customer_id, t.garment_group_no, sum(t.quantidade) AS pecas
  FROM clientes c JOIN tx t ON t.customer_id = c.customer_id AND t.semana BETWEEN c.w + 1 AND c.w + 26
  GROUP BY c.w, c.customer_id, t.garment_group_no
),
-- peça, base inteira: vendas e preço antes de w
peca AS (
  SELECT r.w, t.article_id,
         sum(CASE WHEN t.semana = r.w + 1 THEN t.quantidade ELSE 0 END) AS peca_vendas_1s,
         sum(CASE WHEN t.semana <= r.w + 4 THEN t.quantidade ELSE 0 END) AS peca_vendas_4s,
         sum(t.quantidade) AS peca_vendas_26s,
         count(DISTINCT CASE WHEN t.semana = r.w + 1 THEN t.customer_id END) AS peca_clientes_1s,
         avg(CASE WHEN t.semana = r.w + 1 THEN t.preco_x59000 END) AS peca_preco_1s,
         max(t.preco_x59000) AS peca_preco_max_26s
  FROM refs r JOIN tx t ON t.semana BETWEEN r.w + 1 AND r.w + 26
  GROUP BY r.w, t.article_id
),
primeira AS (SELECT article_id, min(t_dat) AS d0 FROM hm.silver.transactions GROUP BY article_id)
SELECT c.semana, c.customer_id, c.article_id, c.na_amostra,
       CASE WHEN r.article_id IS NOT NULL THEN 1 ELSE 0 END AS comprou,
       c.pos_c0, c.pos_c1, c.pos_c2, c.pos_c3, c.pos_c4,
       (CASE WHEN c.pos_c0 IS NOT NULL THEN 1 ELSE 0 END + CASE WHEN c.pos_c1 IS NOT NULL THEN 1 ELSE 0 END
        + CASE WHEN c.pos_c2 IS NOT NULL THEN 1 ELSE 0 END + CASE WHEN c.pos_c3 IS NOT NULL THEN 1 ELSE 0 END
        + CASE WHEN c.pos_c4 IS NOT NULL THEN 1 ELSE 0 END) AS n_fontes,
       coalesce(cp.cli_peca_4s, 0) AS cli_peca_4s,
       coalesce(cp.cli_peca_12s, 0) AS cli_peca_12s,
       coalesce(cp.cli_peca_26s, 0) AS cli_peca_26s,
       cp.cli_peca_semanas_desde,
       coalesce(cm.cli_modelo_26s, 0) AS cli_modelo_26s,
       cl.cli_dias_26s, cl.cli_pecas_26s, cl.cli_semanas_desde, cl.cli_part_online,
       hm.gold.razao(cg.pecas, cl.cli_pecas_26s) AS cli_part_grupo_da_peca,
       hm.gold.razao(cn.pecas, cl.cli_pecas_26s) AS cli_part_linha_da_peca,
       cu.age AS cli_idade,
       coalesce(pc.peca_vendas_1s, 0) AS peca_vendas_1s,
       coalesce(pc.peca_vendas_4s, 0) AS peca_vendas_4s,
       coalesce(pc.peca_vendas_26s, 0) AS peca_vendas_26s,
       coalesce(pc.peca_clientes_1s, 0) AS peca_clientes_1s,
       hm.gold.razao(pc.peca_vendas_1s, pc.peca_vendas_4s) AS peca_tendencia,
       hm.gold.razao(pc.peca_preco_1s, pc.peca_preco_max_26s) AS peca_preco_rel_max,
       CASE WHEN f.d0 < date_sub(p.data_fim, 7 * c.semana + 6)
            THEN datediff(date_sub(p.data_fim, 7 * c.semana + 6), f.d0) END AS peca_idade_dias,
       a.index_group_no, a.garment_group_no, a.product_type_no, a.perceived_colour_master_id
FROM cand c
CROSS JOIN params p
JOIN hm.silver.articles a ON a.article_id = c.article_id
LEFT JOIN hm.silver.customers cu ON cu.customer_id = c.customer_id
LEFT JOIN primeira f ON f.article_id = c.article_id
LEFT JOIN hm.gold.rotulos_semana r ON r.semana = c.semana AND r.customer_id = c.customer_id AND r.article_id = c.article_id
LEFT JOIN cli_peca cp ON cp.w = c.semana AND cp.customer_id = c.customer_id AND cp.article_id = c.article_id
LEFT JOIN cli_modelo cm ON cm.w = c.semana AND cm.customer_id = c.customer_id AND cm.product_code = a.product_code
LEFT JOIN cli cl ON cl.w = c.semana AND cl.customer_id = c.customer_id
LEFT JOIN cli_grupo cg ON cg.w = c.semana AND cg.customer_id = c.customer_id AND cg.index_group_no = a.index_group_no
LEFT JOIN cli_linha cn ON cn.w = c.semana AND cn.customer_id = c.customer_id AND cn.garment_group_no = a.garment_group_no
LEFT JOIN peca pc ON pc.w = c.semana AND pc.article_id = c.article_id;
