-- =====================================================================
-- Silver · customers — limpeza (skill /limpeza, modo Databricks)
-- Regras: decisão nº 11 (regras 10 a 13), nº 14 (idade) e nº 15 (CEP).
-- Esperado (perfil): 1.371.980 linhas, 0 rejeitadas.
-- Passos 1, 3 e 4 GRAVAM: cada um roda só depois do "sim" do Caio.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Passo 1 (grava): classificar. Ordem: invalid_number -> invalid_flag -> null_key -> duplicate_key.
-- ---------------------------------------------------------------------
CREATE OR REPLACE TABLE hm.silver.customers_stg AS
WITH tipado AS (
  SELECT b.*,
         try_cast(trim(b.age) AS DOUBLE) AS age_num,
         count(*) OVER (PARTITION BY trim(b.postal_code)) AS clientes_no_cep
  FROM hm.bronze.customers b
),
regras AS (
  SELECT *,
    CASE
      -- idade preenchida que não converte ou não é inteira: rejeitada, nunca vira nula
      WHEN nullif(trim(age), '') IS NOT NULL AND (age_num IS NULL OR age_num <> floor(age_num)) THEN 'invalid_number'
      -- regra 10: FN/Active só podem ser '1.0' ou vazio; outro valor viraria "falso" em silêncio
      WHEN nullif(trim(FN), '') IS NOT NULL AND trim(FN) <> '1.0' THEN 'invalid_flag'
      WHEN nullif(trim(Active), '') IS NOT NULL AND trim(Active) <> '1.0' THEN 'invalid_flag'
      WHEN nullif(trim(customer_id), '') IS NULL THEN 'null_key'
    END AS _regra
  FROM tipado
)
SELECT *,
  CASE WHEN _regra IS NULL
        AND count(*) OVER (PARTITION BY _regra IS NULL, trim(customer_id)) > 1 THEN 'duplicate_key'
       ELSE _regra END AS _regra_final
FROM regras;

-- ---------------------------------------------------------------------
-- Passo 2 (só lê): conferir antes de gravar.
-- Esperado: FN verdadeiro 476.930, Active verdadeiro 464.404, None->NONE 2,
-- idade vazia 15.861, cep_suspeito 120.303.
-- ---------------------------------------------------------------------
SELECT count(*)                           AS bruto,
       count_if(_regra_final IS NULL)     AS limpo,
       count_if(_regra_final IS NOT NULL) AS rejeitado,
       round(100 * count_if(_regra_final IS NOT NULL) / count(*), 3) AS pct_rejeitado,
       (SELECT count(*) FROM hm.bronze.customers) AS bruto_direto
FROM hm.silver.customers_stg;

SELECT count_if(trim(FN) = '1.0')                        AS fn_verdadeiro,
       count_if(trim(Active) = '1.0')                    AS active_verdadeiro,
       count_if(trim(fashion_news_frequency) = 'None')   AS none_para_NONE,
       count_if(age_num IS NULL)                         AS idade_vazia,
       count_if(clientes_no_cep > 10000)                 AS cep_suspeito,
       count(DISTINCT CASE WHEN clientes_no_cep > 10000 THEN trim(postal_code) END) AS ceps_suspeitos
FROM hm.silver.customers_stg
WHERE _regra_final IS NULL;

SELECT _regra_final, count(*) AS linhas
FROM hm.silver.customers_stg WHERE _regra_final IS NOT NULL GROUP BY 1 ORDER BY 2 DESC;

-- ---------------------------------------------------------------------
-- Passo 3 (grava): final (com trava do limite) e rejeitados.
-- ---------------------------------------------------------------------
CREATE OR REPLACE TABLE hm.silver.customers AS
WITH params AS (
  SELECT 0.01  AS limite_rejeicao,                               -- config/limpeza.yaml: limite_rejeicao
         10000 AS limite_cep_suspeito                            -- config/limpeza.yaml: limite_cep_suspeito
),
trava AS (
  SELECT assert_true(count_if(s._regra_final IS NOT NULL) / count(*) <= max(p.limite_rejeicao),
                     'customers: rejeicao acima do limite') AS _ok
  FROM hm.silver.customers_stg s CROSS JOIN params p
)
SELECT
  trim(s.customer_id) AS customer_id,
  -- regra 10: '1.0' -> verdadeiro; vazio -> falso (hipótese: "sem marcação")
  coalesce(trim(s.FN) = '1.0', false)     AS fn,
  coalesce(trim(s.Active) = '1.0', false) AS active,
  trim(s.club_member_status) AS club_member_status,              -- vazio fica vazio
  -- regra 11: None -> NONE; vazio fica vazio (rótulo "não informado" no painel)
  CASE WHEN trim(s.fashion_news_frequency) = 'None' THEN 'NONE' ELSE trim(s.fashion_news_frequency) END AS fashion_news_frequency,
  -- regra 12 e decisão nº 14: idade inteira, vazia fica vazia, nunca preenchida; faixas só na fase C1
  CAST(s.age_num AS INT) AS age,
  s.age_num IS NOT NULL  AS idade_informada,
  trim(s.postal_code) AS postal_code,
  -- regra 13 e decisão nº 15
  s.clientes_no_cep > (SELECT limite_cep_suspeito FROM params) AS cep_suspeito,
  s._arquivo_origem,
  current_timestamp() AS _processado_em
FROM hm.silver.customers_stg s CROSS JOIN trava
WHERE s._regra_final IS NULL
  AND trava._ok IS NULL;

CREATE OR REPLACE TABLE hm.silver.customers_rejected AS
SELECT s.* EXCEPT (age_num, clientes_no_cep, _regra, _regra_final),
       s._regra_final AS _regra,
       CASE s._regra_final
         WHEN 'invalid_number' THEN 'idade preenchida que não é número inteiro (decisão nº 11, regra 12)'
         WHEN 'invalid_flag'   THEN 'FN ou Active com valor diferente de 1.0 ou vazio (decisão nº 11, regra 10)'
         WHEN 'null_key'       THEN 'customer_id vazio (decisão nº 11)'
         WHEN 'duplicate_key'  THEN 'customer_id repetido: todas as linhas da chave saem (decisão nº 11)'
       END AS _motivo,
       current_timestamp() AS _processado_em
FROM hm.silver.customers_stg s
WHERE s._regra_final IS NOT NULL;

-- ---------------------------------------------------------------------
-- Passo 4 (grava): apagar a passagem.
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS hm.silver.customers_stg;
