-- =====================================================================
-- Gold do painel · conferência por outro caminho (só leitura).
-- Cada consulta recalcula um número direto da silver, por datas (não pelo índice de semana) e sem as
-- funções hm.gold.razao/variacao, e compara com a gold. Coluna `ok` = true esperado em todas.
-- Gabarito congelado: totais da silver em docs/limpeza_hm.md (valor 52.194.112.469; 31.788.324 peças).
-- =====================================================================

-- C1. vendas_semana: semanas 0–103 + os 3 dias da semana 104 = total da silver = gabarito da limpeza.
WITH g AS (SELECT sum(valor_x59000) v, sum(pecas) q FROM hm.gold.vendas_semana WHERE canal = 'todos'),
     r AS (SELECT sum(CAST(preco_x59000 AS DECIMAL(38,0)) * quantidade) v, sum(quantidade) q
           FROM hm.silver.transactions WHERE t_dat < DATE'2018-09-26')
SELECT 'C1 vendas_semana + semana 104 = gabarito' AS checagem, g.v + r.v AS valor, g.q + r.q AS pecas,
       g.v + r.v = 52194112469 AND g.q + r.q = 31788324 AS ok
FROM g CROSS JOIN r;

-- C2. vendas_semana: canal 1 + canal 2 = todos em valor, peças e cestas, toda semana.
SELECT 'C2 canais somam o todos' AS checagem,
       count_if(t.valor_x59000 <> c.v OR t.pecas <> c.q OR t.cestas <> c.k) AS semanas_diferentes,
       count_if(t.valor_x59000 <> c.v OR t.pecas <> c.q OR t.cestas <> c.k) = 0 AS ok
FROM hm.gold.vendas_semana t
JOIN (SELECT semana, sum(valor_x59000) v, sum(pecas) q, sum(cestas) k FROM hm.gold.vendas_semana
      WHERE canal <> 'todos' GROUP BY semana) c ON c.semana = t.semana
WHERE t.canal = 'todos';

-- C3. kpi_periodo: clientes, cestas e valor das últimas 52 semanas e do ano anterior, por datas.
WITH r AS (
  SELECT count(DISTINCT CASE WHEN t_dat BETWEEN DATE'2019-09-25' AND DATE'2020-09-22' THEN customer_id END) cli,
         count(DISTINCT CASE WHEN t_dat BETWEEN DATE'2019-09-25' AND DATE'2020-09-22'
                             THEN concat(customer_id, '|', t_dat, '|', sales_channel_id) END) cestas,
         sum(CASE WHEN t_dat BETWEEN DATE'2019-09-25' AND DATE'2020-09-22'
                  THEN CAST(preco_x59000 AS DECIMAL(38,0)) * quantidade END) v,
         count(DISTINCT CASE WHEN t_dat BETWEEN DATE'2018-09-26' AND DATE'2019-09-24' THEN customer_id END) cli_aa
  FROM hm.silver.transactions
)
SELECT 'C3 kpi 52 semanas por datas' AS checagem, r.cli, g.clientes, r.cestas, g.cestas, r.cli_aa, g.clientes_aa,
       r.cli = g.clientes AND r.cestas = g.cestas AND r.v = g.valor_x59000 AND r.cli_aa = g.clientes_aa AS ok
FROM r CROSS JOIN hm.gold.kpi_periodo g
WHERE g.periodo = 'ultimas_52s' AND g.canal = 'todos';

-- C4. mix_departamento: cada dimensão soma o valor do kpi_periodo e as participações somam 1.
SELECT 'C4 mix soma o kpi' AS checagem,
       count_if(m.v <> k.valor_x59000) AS recortes_diferentes,
       max(abs(m.p - 1)) AS maior_desvio_part,
       count_if(m.v <> k.valor_x59000) = 0 AND max(abs(m.p - 1)) < 1e-9 AS ok
FROM (SELECT periodo, canal, dimensao, sum(valor_x59000) v, sum(part_valor) p
      FROM hm.gold.mix_departamento GROUP BY periodo, canal, dimensao) m
JOIN hm.gold.kpi_periodo k ON k.periodo = m.periodo AND k.canal = m.canal;

-- C5. mix_departamento: top 3 linhas (garment_group) das últimas 4 semanas, direto da silver por datas.
WITH r AS (
  SELECT a.garment_group_name item, sum(CAST(t.preco_x59000 AS DECIMAL(38,0)) * t.quantidade) v
  FROM hm.silver.transactions t JOIN hm.silver.articles a ON a.article_id = t.article_id
  WHERE t.t_dat BETWEEN DATE'2020-08-26' AND DATE'2020-09-22'
  GROUP BY a.garment_group_name
)
SELECT 'C5 top linhas 4 semanas' AS checagem, count(*) AS linhas, count_if(r.v = m.valor_x59000) AS iguais,
       count(*) = count_if(r.v = m.valor_x59000) AS ok
FROM r JOIN hm.gold.mix_departamento m
  ON m.item = r.item AND m.periodo = 'ultimas_4s' AND m.canal = 'todos' AND m.dimensao = 'linha';

-- C6. preco_referencia_peca: toda peça vendida tem referência, e ela fica entre o menor e o maior preço da janela.
WITH primeira AS (SELECT article_id, min(t_dat) d0 FROM hm.silver.transactions GROUP BY article_id),
     janela AS (
  SELECT t.article_id, min(t.preco_x59000) mn, max(t.preco_x59000) mx
  FROM hm.silver.transactions t JOIN primeira f ON f.article_id = t.article_id
  WHERE datediff(t.t_dat, f.d0) < 28 GROUP BY t.article_id)
SELECT 'C6 preço cheio dentro da janela' AS checagem, count(*) AS pecas, count(r.article_id) AS com_referencia,
       count_if(r.preco_cheio_x59000 < j.mn OR r.preco_cheio_x59000 > j.mx) AS fora,
       count(*) = count(r.article_id) AND count_if(r.preco_cheio_x59000 < j.mn OR r.preco_cheio_x59000 > j.mx) = 0 AS ok
FROM janela j LEFT JOIN hm.gold.preco_referencia_peca r ON r.article_id = j.article_id;

-- C7. preco_relativo: parcela do valor abaixo do preço cheio na semana 0 (16–22/09/2020), por datas.
WITH r AS (
  SELECT sum(CAST(t.preco_x59000 AS DECIMAL(38,0)) * t.quantidade) v,
         sum(CASE WHEN t.preco_x59000 <= 0.9 * p.preco_cheio_x59000
                  THEN CAST(t.preco_x59000 AS DECIMAL(38,0)) * t.quantidade ELSE 0 END) va
  FROM hm.silver.transactions t JOIN hm.gold.preco_referencia_peca p ON p.article_id = t.article_id
  WHERE t.t_dat BETWEEN DATE'2020-09-16' AND DATE'2020-09-22'
)
SELECT 'C7 abaixo do preço cheio semana 0' AS checagem, CAST(r.va AS DOUBLE) / CAST(r.v AS DOUBLE) AS outro_caminho,
       g.part_valor_abaixo AS gold,
       abs(CAST(r.va AS DOUBLE) / CAST(r.v AS DOUBLE) - g.part_valor_abaixo) < 1e-12 AND r.v = g.valor_x59000 AS ok
FROM r CROSS JOIN hm.gold.preco_relativo g
WHERE g.semana = 0 AND g.canal = 'todos' AND g.dimensao = 'total';

-- C8. ciclo_vida_peca: peças lançadas contadas por datas (1ª venda de 15/11/2018 a 25/03/2020) e curva soma 1.
WITH r AS (
  SELECT count(*) n FROM (SELECT article_id, min(t_dat) d0 FROM hm.silver.transactions GROUP BY article_id)
  WHERE d0 BETWEEN DATE'2018-11-15' AND DATE'2020-03-25'
),
g AS (
  SELECT max(artigos_lancados) n, sum(part_valor_vida) s, max(part_valor_vida_acum) acum
  FROM hm.gold.ciclo_vida_peca WHERE dimensao = 'total'
)
SELECT 'C8 ciclo: lançadas e curva' AS checagem, r.n AS outro_caminho, g.n AS gold, g.s AS soma_curva,
       r.n = g.n AND abs(g.s - 1) < 1e-9 AND abs(g.acum - 1) < 1e-9 AS ok
FROM r CROSS JOIN g;

-- C9. clientes_novos_recompra: junho/2020 por outro caminho (EXISTS em vez de lag/lead).
WITH dias AS (SELECT DISTINCT customer_id, t_dat FROM hm.silver.transactions),
     jun AS (SELECT customer_id, min(t_dat) f FROM dias
             WHERE t_dat BETWEEN DATE'2020-06-01' AND DATE'2020-06-30' GROUP BY customer_id),
     marc AS (
  SELECT j.customer_id,
         EXISTS (SELECT 1 FROM dias d WHERE d.customer_id = j.customer_id
                 AND d.t_dat < j.f AND d.t_dat >= date_sub(j.f, 182)) AS tem_anterior,
         EXISTS (SELECT 1 FROM dias d WHERE d.customer_id = j.customer_id
                 AND d.t_dat > j.f AND d.t_dat <= date_add(j.f, 56)) AS voltou
  FROM jun j),
     r AS (SELECT count_if(NOT tem_anterior) novos, count_if(NOT tem_anterior AND voltou) novos_volta,
                  count(*) todos FROM marc)
SELECT 'C9 novos e recompra jun/2020' AS checagem, r.novos, g.clientes, r.novos_volta, g.clientes_recompra,
       r.novos = g.clientes AND r.novos_volta = g.clientes_recompra
       AND r.todos = (SELECT clientes FROM hm.gold.clientes_novos_recompra
                      WHERE mes = DATE'2020-06-01' AND tipo_cliente = 'todos') AS ok
FROM r CROSS JOIN hm.gold.clientes_novos_recompra g
WHERE g.mes = DATE'2020-06-01' AND g.tipo_cliente = 'novo';
