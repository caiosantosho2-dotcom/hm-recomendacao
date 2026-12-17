-- =====================================================================
-- Fase 6 · testes do O1 (só leitura; rodados uma vez, no fim). `ok` = true esperado em todos.
-- =====================================================================

-- T1. Vazamento: nenhuma variável de tempo aponta para a semana avaliada ou depois.
SELECT 'T1 vazamento: distâncias >= 1 semana e idade > 0' AS teste,
       min(cli_peca_semanas_desde) AS min_peca, min(cli_semanas_desde) AS min_cliente, min(peca_idade_dias) AS min_idade,
       min(cli_peca_semanas_desde) >= 1 AND min(cli_semanas_desde) >= 1 AND min(peca_idade_dias) > 0 AS ok
FROM hm.gold.features_semana;

-- T2. Vendas da peça na semana anterior, por datas direto da silver (semana 0 → 09 a 15/09/2020).
WITH r AS (
  SELECT article_id, sum(quantidade) AS v FROM hm.silver.transactions
  WHERE t_dat BETWEEN DATE'2020-09-09' AND DATE'2020-09-15' GROUP BY article_id
),
f AS (SELECT DISTINCT article_id, peca_vendas_1s FROM hm.gold.features_semana WHERE semana = 0)
SELECT 'T2 peca_vendas_1s por datas (semana 0)' AS teste, count(*) AS pecas,
       count_if(f.peca_vendas_1s <> coalesce(r.v, 0)) AS diferentes,
       count_if(f.peca_vendas_1s <> coalesce(r.v, 0)) = 0 AS ok
FROM f LEFT JOIN r ON r.article_id = f.article_id;

-- T3. Rótulo por outro caminho: pares (cliente, peça) comprados de 16 a 22/09/2020 que estão entre as candidatas.
WITH compras AS (
  SELECT DISTINCT customer_id, article_id FROM hm.silver.transactions
  WHERE t_dat BETWEEN DATE'2020-09-16' AND DATE'2020-09-22'
)
SELECT 'T3 positivos da semana 0 por datas' AS teste,
       count(*) AS outro_caminho, (SELECT sum(comprou) FROM hm.gold.features_semana WHERE semana = 0) AS gold,
       count(*) = (SELECT sum(comprou) FROM hm.gold.features_semana WHERE semana = 0) AS ok
FROM compras c JOIN hm.gold.candidatos_semana k
  ON k.semana = 0 AND k.customer_id = c.customer_id AND k.article_id = c.article_id;

-- T4. Lista O1: exatamente 12 peças por cliente, e todo comprador das semanas de teste tem lista.
WITH n AS (SELECT semana, customer_id, count(*) AS k FROM hm.gold.listas_o1 GROUP BY semana, customer_id),
     comp AS (SELECT DISTINCT semana, customer_id FROM hm.gold.rotulos_semana WHERE semana IN (0, 2, 3, 4, 5))
SELECT 'T4 O1 com 12 peças para todo comprador' AS teste,
       count(*) AS compradores, count(n.k) AS com_lista, count_if(n.k <> 12) AS tamanho_errado,
       count(*) = count(n.k) AND count_if(n.k <> 12) = 0 AS ok
FROM comp c LEFT JOIN n ON n.semana = c.semana AND n.customer_id = c.customer_id;

-- T5. MAP@12 do O1 por um segundo caminho (arrays), contra hm.gold.avaliacao.
WITH lista AS (
  SELECT semana, customer_id,
         transform(array_sort(collect_list(struct(posicao, article_id))), x -> x.article_id) AS pecas
  FROM hm.gold.listas_o1 GROUP BY semana, customer_id
),
rot AS (
  SELECT semana, customer_id, collect_set(article_id) AS compradas
  FROM hm.gold.rotulos_semana WHERE semana IN (0, 2, 3, 4, 5) GROUP BY semana, customer_id
),
ap AS (
  SELECT r.semana,
         aggregate(sequence(1, 12), CAST(0.0 AS DOUBLE),
                   (acc, k) -> acc + CASE WHEN array_contains(r.compradas, element_at(l.pecas, k))
                                          THEN size(filter(slice(l.pecas, 1, k), x -> array_contains(r.compradas, x))) / k
                                          ELSE 0 END)
           / least(size(r.compradas), 12) AS ap12
  FROM rot r JOIN lista l ON l.semana = r.semana AND l.customer_id = r.customer_id
),
m AS (SELECT semana, avg(ap12) AS map12 FROM ap GROUP BY semana)
SELECT 'T5 MAP@12 do O1 por arrays' AS teste, count(*) AS semanas,
       max(abs(m.map12 - a.map12)) AS maior_diferenca,
       max(abs(m.map12 - a.map12)) < 1e-12 AS ok
FROM m JOIN hm.gold.avaliacao a ON a.escopo = 'base' AND a.lista = 'O1' AND a.corte = 'total' AND a.semana = m.semana;
