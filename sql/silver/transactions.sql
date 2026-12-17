-- =====================================================================
-- Silver · transactions — limpeza (skill /limpeza, modo Databricks)
-- Regras: decisão nº 4 e nº 11 (regras 14 a 17), nº 12 (preço INT), nº 13 (preço relativo).
-- Grão muda: bronze = 1 linha por unidade; silver = 1 linha por
-- (dia, cliente, peça, preço, canal) com `quantidade`.
-- Esperado (perfil): 31.788.324 linhas na bronze -> 28.813.419 linhas na silver,
-- soma de quantidade = 31.788.324, 0 rejeitadas.
-- Passos 1, 3 e 4 GRAVAM: cada um roda só depois do "sim" do Caio.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Passo 1 (grava): classificar linha a linha (ainda no grão da bronze).
-- Ordem: invalid_date / invalid_number -> null_key -> preco_nao_positivo.
-- Sem duplicate_key: linha repetida não é erro, vira quantidade (decisão nº 4).
-- ---------------------------------------------------------------------
CREATE OR REPLACE TABLE hm.silver.transactions_stg AS
WITH tipado AS (
  SELECT b.*,
         try_cast(trim(b.t_dat) AS DATE)            AS t_dat_dt,
         try_cast(trim(b.price) AS DOUBLE)          AS price_num,
         try_cast(trim(b.sales_channel_id) AS INT)  AS canal_int
  FROM hm.bronze.transactions b
)
SELECT *,
  CAST(round(price_num * 59000) AS INT) AS preco_x59000,         -- config/limpeza.yaml: escala_preco (decisão nº 12)
  CASE
    WHEN nullif(trim(t_dat), '') IS NOT NULL AND t_dat_dt IS NULL THEN 'invalid_date'
    WHEN nullif(trim(price), '') IS NOT NULL AND price_num IS NULL THEN 'invalid_number'
    WHEN nullif(trim(sales_channel_id), '') IS NOT NULL AND canal_int IS NULL THEN 'invalid_number'
    WHEN nullif(trim(customer_id), '') IS NULL
      OR nullif(trim(article_id), '') IS NULL
      OR t_dat_dt IS NULL THEN 'null_key'
    WHEN price_num <= 0 THEN 'preco_nao_positivo'                -- regra 14; preço nulo não cai aqui
  END AS _regra_final
FROM tipado;

-- ---------------------------------------------------------------------
-- Passo 2 (só lê): conferir antes de gravar.
-- Esperado: bruto 31.788.324 = bruto_direto; grupos 28.813.419;
-- grupos com quantidade >= 6: 16.927.
-- ---------------------------------------------------------------------
SELECT count(*)                           AS bruto,
       count_if(_regra_final IS NULL)     AS limpo_linhas,
       count_if(_regra_final IS NOT NULL) AS rejeitado,
       round(100 * count_if(_regra_final IS NOT NULL) / count(*), 3) AS pct_rejeitado,
       (SELECT count(*) FROM hm.bronze.transactions) AS bruto_direto
FROM hm.silver.transactions_stg;

SELECT count(*)              AS grupos,
       sum(n)                AS soma_quantidade,
       count_if(n >= 6)      AS grupos_quantidade_atipica,
       max(n)                AS maior_quantidade
FROM (SELECT count(*) AS n
      FROM hm.silver.transactions_stg
      WHERE _regra_final IS NULL
      GROUP BY t_dat_dt, trim(customer_id), trim(article_id), preco_x59000, canal_int);

SELECT _regra_final, count(*) AS linhas
FROM hm.silver.transactions_stg WHERE _regra_final IS NOT NULL GROUP BY 1 ORDER BY 2 DESC;

-- ---------------------------------------------------------------------
-- Passo 3 (grava): final agrupada (com trava do limite) e rejeitados.
-- ---------------------------------------------------------------------
CREATE OR REPLACE TABLE hm.silver.transactions AS
WITH params AS (
  SELECT 0.01 AS limite_rejeicao,                                -- config/limpeza.yaml: limite_rejeicao
         6    AS limite_quantidade_atipica                       -- config/limpeza.yaml: limite_quantidade_atipica
),
trava AS (
  SELECT assert_true(count_if(s._regra_final IS NOT NULL) / count(*) <= max(p.limite_rejeicao),
                     'transactions: rejeicao acima do limite') AS _ok
  FROM hm.silver.transactions_stg s CROSS JOIN params p
),
agrupado AS (
  -- regra 15 / decisão nº 4: linhas idênticas viram quantidade; nenhuma some
  SELECT s.t_dat_dt AS t_dat,
         trim(s.customer_id) AS customer_id,
         trim(s.article_id)  AS article_id,
         s.preco_x59000,
         s.canal_int AS sales_channel_id,
         count(*) AS quantidade
  FROM hm.silver.transactions_stg s CROSS JOIN trava
  WHERE s._regra_final IS NULL
    AND trava._ok IS NULL                                        -- usa a trava, para o otimizador não descartá-la
  GROUP BY s.t_dat_dt, trim(s.customer_id), trim(s.article_id), s.preco_x59000, s.canal_int
)
SELECT a.t_dat,
       a.customer_id,
       a.article_id,
       a.preco_x59000,
       a.sales_channel_id,                                       -- rótulos "canal 1"/"canal 2" (2 provavelmente online)
       a.quantidade,
       -- regra 16: marca, não apaga
       a.quantidade >= (SELECT limite_quantidade_atipica FROM params) AS quantidade_atipica,
       -- regra 17 / decisão nº 13: só descritivo; inclui o próprio dia; o modelo recalcula na data de corte
       round(a.preco_x59000 / max(a.preco_x59000) OVER (PARTITION BY a.article_id ORDER BY a.t_dat
                                                         RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW), 6) AS preco_relativo,
       current_timestamp() AS _processado_em
FROM agrupado a;

CREATE OR REPLACE TABLE hm.silver.transactions_rejected AS
SELECT s.* EXCEPT (t_dat_dt, price_num, canal_int, preco_x59000, _regra_final),
       s._regra_final AS _regra,
       CASE s._regra_final
         WHEN 'invalid_date'       THEN 't_dat preenchida que não é data (decisão nº 11, regra 14)'
         WHEN 'invalid_number'     THEN 'price ou sales_channel_id preenchido que não é número (decisão nº 11, regra 14)'
         WHEN 'null_key'           THEN 'customer_id, article_id ou t_dat vazio (decisão nº 11)'
         WHEN 'preco_nao_positivo' THEN 'preço menor ou igual a zero (decisão nº 11, regra 14)'
       END AS _motivo,
       current_timestamp() AS _processado_em
FROM hm.silver.transactions_stg s
WHERE s._regra_final IS NOT NULL;

-- ---------------------------------------------------------------------
-- Passo 4 (grava): apagar a passagem.
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS hm.silver.transactions_stg;
