-- =====================================================================
-- Gold · avaliacao_ic: diferenças entre listas com IC 95% por bootstrap de Poisson por cliente.
-- Períodos: 'semana 0' (teste final) e 'semanas 2-5' (teste no passado, cliente = unidade, semanas somadas).
-- Comparações (família para Holm, por período): O0a − C0 (MAP e acerto; total, novo, recorrente),
-- C1 − C0 (MAP), O0a − C2 (MAP: a união acrescenta algo à recompra sozinha?);
-- fase 6: O1 − O0a (MAP: total, novo, recorrente; acerto), ganho relativo sobre a O0a;
-- O1h − O0a e O1h − O1 (MAP total; decisão nº 45), ganho relativo sobre a O0a e o O1;
-- fase 7: O1h − C0 (MAP e acerto, total) para a página do gestor (decisão nº 46), ganho relativo sobre a C0.
-- p bootstrap = 2 × min(fração de réplicas ≤ 0, fração ≥ 0); 200 réplicas → p mínimo informável < 0,005.
-- GRAVA (autorizado para a fase 4 em 17/12/2026).
-- =====================================================================
CREATE OR REPLACE TABLE hm.gold.avaliacao_ic AS
WITH params AS (SELECT 200 AS replicas),                       -- config/candidatos.yaml: replicas_bootstrap; semente 'b' no hash
base AS (
  SELECT CASE WHEN semana = 0 THEN 'semana 0' ELSE 'semanas 2-5' END AS periodo,
         customer_id, tipo_cliente, lista, ap12, acertou
  FROM hm.gold.ap_cliente
  WHERE escopo = 'base' AND semana IN (0, 2, 3, 4, 5) AND lista IN ('C0', 'C1', 'C2', 'O0a', 'O1', 'O1h')
),
com_corte AS (
  SELECT *, 'total' AS corte FROM base UNION ALL SELECT *, tipo_cliente FROM base
),
por_cliente AS (
  -- unidade independente = cliente; n = semanas em que comprou no período/corte
  SELECT periodo, corte, customer_id,
         count_if(lista = 'C0') AS n,
         sum(CASE WHEN lista = 'C0'  THEN ap12 END) AS ap_c0,
         sum(CASE WHEN lista = 'C1'  THEN ap12 END) AS ap_c1,
         sum(CASE WHEN lista = 'C2'  THEN ap12 END) AS ap_c2,
         sum(CASE WHEN lista = 'O0a' THEN ap12 END) AS ap_o0,
         sum(CASE WHEN lista = 'O1'  THEN ap12 END) AS ap_o1,
         sum(CASE WHEN lista = 'O1h' THEN ap12 END) AS ap_o1h,
         sum(CASE WHEN lista = 'C0'  THEN acertou END) AS ac_c0,
         sum(CASE WHEN lista = 'O0a' THEN acertou END) AS ac_o0,
         sum(CASE WHEN lista = 'O1'  THEN acertou END) AS ac_o1,
         sum(CASE WHEN lista = 'O1h' THEN acertou END) AS ac_o1h
  FROM com_corte GROUP BY periodo, corte, customer_id
),
comparacoes AS (
  SELECT * FROM VALUES
    ('O0a − C0', 'map12',  'total'), ('O0a − C0', 'map12', 'novo'), ('O0a − C0', 'map12', 'recorrente'),
    ('O0a − C0', 'acerto', 'total'), ('C1 − C0', 'map12', 'total'), ('O0a − C2', 'map12', 'total'),
    ('O1 − O0a', 'map12', 'total'), ('O1 − O0a', 'map12', 'novo'), ('O1 − O0a', 'map12', 'recorrente'),
    ('O1 − O0a', 'acerto', 'total'), ('O1h − O0a', 'map12', 'total'), ('O1h − O1', 'map12', 'total'),
    ('O1h − C0', 'map12', 'total'), ('O1h − C0', 'acerto', 'total')
    AS t(comparacao, metrica, corte)
),
valores AS (
  SELECT p.periodo, k.comparacao, k.metrica, k.corte, p.customer_id, p.n,
         CASE WHEN k.comparacao = 'O0a − C0' AND k.metrica = 'map12'  THEN p.ap_o0 - p.ap_c0
              WHEN k.comparacao = 'O0a − C0' AND k.metrica = 'acerto' THEN 100 * (p.ac_o0 - p.ac_c0)
              WHEN k.comparacao = 'C1 − C0' THEN p.ap_c1 - p.ap_c0
              WHEN k.comparacao = 'O0a − C2' THEN p.ap_o0 - p.ap_c2
              WHEN k.comparacao = 'O1 − O0a' AND k.metrica = 'map12'  THEN p.ap_o1 - p.ap_o0
              WHEN k.comparacao = 'O1 − O0a' AND k.metrica = 'acerto' THEN 100 * (p.ac_o1 - p.ac_o0)
              WHEN k.comparacao = 'O1h − O0a' THEN p.ap_o1h - p.ap_o0
              WHEN k.comparacao = 'O1h − O1' THEN p.ap_o1h - p.ap_o1
              WHEN k.comparacao = 'O1h − C0' AND k.metrica = 'map12'  THEN p.ap_o1h - p.ap_c0
              WHEN k.comparacao = 'O1h − C0' AND k.metrica = 'acerto' THEN 100 * (p.ac_o1h - p.ac_c0) END AS dif,
         CASE WHEN k.comparacao = 'O1h − O1' THEN p.ap_o1
              WHEN k.comparacao IN ('O1 − O0a', 'O1h − O0a') AND k.metrica = 'map12' THEN p.ap_o0
              WHEN k.comparacao = 'O1 − O0a' THEN 100 * p.ac_o0
              WHEN k.metrica = 'map12' THEN p.ap_c0 ELSE 100 * p.ac_c0 END AS ref
  FROM por_cliente p JOIN comparacoes k ON k.corte = p.corte
),
ponto AS (
  SELECT periodo, comparacao, metrica, corte, count(DISTINCT customer_id) AS clientes, sum(n) AS clientes_semana,
         sum(dif) / sum(n) AS diferenca, sum(ref) / sum(n) AS valor_c0_ou_c2
  FROM valores GROUP BY periodo, comparacao, metrica, corte
),
pesos AS (
  -- mesmo peso para o cliente em todas as comparações da réplica (comparação pareada); semente 'b'
  SELECT v.*, r.r,
         CASE WHEN u < 0.3679 THEN 0 WHEN u < 0.7358 THEN 1 WHEN u < 0.9197 THEN 2 WHEN u < 0.9810 THEN 3
              WHEN u < 0.9963 THEN 4 WHEN u < 0.9994 THEN 5 ELSE 6 END AS peso
  FROM valores v
  CROSS JOIN (SELECT explode(sequence(1, p.replicas)) AS r FROM params p) r
  CROSS JOIN LATERAL (SELECT pmod(xxhash64(concat(v.customer_id, ':b', r.r)), 1000000) / 1000000.0 AS u)
),
replicas AS (
  SELECT periodo, comparacao, metrica, corte, r, sum(peso * dif) / sum(peso * n) AS dif_r
  FROM pesos GROUP BY periodo, comparacao, metrica, corte, r
),
ic AS (
  SELECT periodo, comparacao, metrica, corte,
         percentile(dif_r, 0.025) AS ic_inf, percentile(dif_r, 0.975) AS ic_sup,
         least(1.0, 2 * least(avg(CASE WHEN dif_r <= 0 THEN 1.0 ELSE 0.0 END),
                              avg(CASE WHEN dif_r >= 0 THEN 1.0 ELSE 0.0 END))) AS p_boot
  FROM replicas GROUP BY periodo, comparacao, metrica, corte
),
juntos AS (
  SELECT pt.*, ic.ic_inf, ic.ic_sup, ic.p_boot,
         row_number() OVER (PARTITION BY pt.periodo ORDER BY ic.p_boot, pt.comparacao, pt.corte, pt.metrica) AS ordem,
         count(*) OVER (PARTITION BY pt.periodo) AS m
  FROM ponto pt JOIN ic USING (periodo, comparacao, metrica, corte)
)
SELECT periodo, comparacao, metrica, corte, clientes, clientes_semana, diferenca, ic_inf, ic_sup,
       100 * diferenca / nullif(CASE WHEN comparacao = 'O0a − C2' THEN NULL ELSE valor_c0_ou_c2 END, 0) AS ganho_relativo_pct,
       p_boot,
       least(1.0, max((m - ordem + 1) * p_boot) OVER (PARTITION BY periodo ORDER BY ordem
                                                      ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)) AS p_holm
FROM juntos;
