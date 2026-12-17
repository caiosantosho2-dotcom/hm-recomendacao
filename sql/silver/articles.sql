-- =====================================================================
-- Silver · articles — limpeza (skill /limpeza, modo Databricks)
-- Regras: decisão nº 11 (regras 1 a 9 do docs/perfil_hm.md, seção 10).
-- Esperado (perfil): 105.542 linhas, 0 rejeitadas.
-- Passos 1, 3 e 4 GRAVAM: cada um roda só depois do "sim" do Caio.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Passo 1 (grava): classificar numa tabela de passagem. Uma linha, um motivo.
-- Ordem fixa: invalid_number -> null_key -> duplicate_key.
-- ---------------------------------------------------------------------
CREATE OR REPLACE TABLE hm.silver.articles_stg AS
WITH tipado AS (
  SELECT b.*,
         -- regra 1: códigos numéricos viram INT; article_id, product_code e index_code ficam texto
         try_cast(trim(b.product_type_no)            AS INT) AS product_type_no_int,
         try_cast(trim(b.graphical_appearance_no)    AS INT) AS graphical_appearance_no_int,
         try_cast(trim(b.colour_group_code)          AS INT) AS colour_group_code_int,
         try_cast(trim(b.perceived_colour_value_id)  AS INT) AS perceived_colour_value_id_int,
         try_cast(trim(b.perceived_colour_master_id) AS INT) AS perceived_colour_master_id_int,
         try_cast(trim(b.department_no)              AS INT) AS department_no_int,
         try_cast(trim(b.index_group_no)             AS INT) AS index_group_no_int,
         try_cast(trim(b.section_no)                 AS INT) AS section_no_int,
         try_cast(trim(b.garment_group_no)           AS INT) AS garment_group_no_int
  FROM hm.bronze.articles b
),
regras AS (
  SELECT *,
    CASE
      WHEN (nullif(trim(product_type_no), '')            IS NOT NULL AND product_type_no_int            IS NULL)
        OR (nullif(trim(graphical_appearance_no), '')    IS NOT NULL AND graphical_appearance_no_int    IS NULL)
        OR (nullif(trim(colour_group_code), '')          IS NOT NULL AND colour_group_code_int          IS NULL)
        OR (nullif(trim(perceived_colour_value_id), '')  IS NOT NULL AND perceived_colour_value_id_int  IS NULL)
        OR (nullif(trim(perceived_colour_master_id), '') IS NOT NULL AND perceived_colour_master_id_int IS NULL)
        OR (nullif(trim(department_no), '')              IS NOT NULL AND department_no_int              IS NULL)
        OR (nullif(trim(index_group_no), '')             IS NOT NULL AND index_group_no_int             IS NULL)
        OR (nullif(trim(section_no), '')                 IS NOT NULL AND section_no_int                 IS NULL)
        OR (nullif(trim(garment_group_no), '')           IS NOT NULL AND garment_group_no_int           IS NULL)
        THEN 'invalid_number'
      WHEN nullif(trim(article_id), '') IS NULL THEN 'null_key'
    END AS _regra
  FROM tipado
)
SELECT *,
  CASE WHEN _regra IS NULL
        AND count(*) OVER (PARTITION BY _regra IS NULL, trim(article_id)) > 1 THEN 'duplicate_key'
       ELSE _regra END AS _regra_final
FROM regras;

-- ---------------------------------------------------------------------
-- Passo 2 (só lê): conferir antes de gravar. Parar se pct_rejeitado > 1%
-- ou se bruto <> bruto_direto, ou se as correções diferirem do perfil.
-- ---------------------------------------------------------------------
SELECT count(*)                           AS bruto,
       count_if(_regra_final IS NULL)     AS limpo,
       count_if(_regra_final IS NOT NULL) AS rejeitado,
       round(100 * count_if(_regra_final IS NOT NULL) / count(*), 3) AS pct_rejeitado,
       (SELECT count(*) FROM hm.bronze.articles) AS bruto_direto
FROM hm.silver.articles_stg;

-- correções (esperado pelo perfil: -1 -> 685, 121, 52, 28, 28; product_group Unknown 121; indefinido 105 em cada uma das 3)
SELECT count_if(perceived_colour_master_id_int = -1) AS desconhecido_familia_cor,
       count_if(product_type_no_int = -1)            AS desconhecido_tipo,
       count_if(trim(product_group_name) = 'Unknown') AS desconhecido_grupo_produto,
       count_if(graphical_appearance_no_int = -1)    AS desconhecido_estampa,
       count_if(colour_group_code_int = -1)          AS desconhecido_cor,
       count_if(perceived_colour_value_id_int = -1)  AS desconhecido_tom,
       count_if(colour_group_code_int <> -1 AND trim(colour_group_name) IN ('Other', 'Undefined', 'undefined'))                       AS indefinido_cor,
       count_if(perceived_colour_value_id_int <> -1 AND trim(perceived_colour_value_name) IN ('Other', 'Undefined', 'undefined'))     AS indefinido_tom,
       count_if(perceived_colour_master_id_int <> -1 AND trim(perceived_colour_master_name) IN ('Other', 'Undefined', 'undefined'))   AS indefinido_familia_cor
FROM hm.silver.articles_stg
WHERE _regra_final IS NULL;

SELECT _regra_final, count(*) AS linhas
FROM hm.silver.articles_stg WHERE _regra_final IS NOT NULL GROUP BY 1 ORDER BY 2 DESC;

-- ---------------------------------------------------------------------
-- Passo 3 (grava): tabela final e rejeitados. A final carrega uma trava:
-- assert_true falha a gravação se a rejeição passar do limite (config/limpeza.yaml).
-- ---------------------------------------------------------------------
CREATE OR REPLACE TABLE hm.silver.articles AS
WITH params AS (
  SELECT 0.01 AS limite_rejeicao                                -- config/limpeza.yaml: limite_rejeicao
),
trava AS (
  SELECT assert_true(count_if(s._regra_final IS NOT NULL) / count(*) <= max(p.limite_rejeicao),
                     'articles: rejeicao acima do limite') AS _ok
  FROM hm.silver.articles_stg s CROSS JOIN params p
)
SELECT
  trim(s.article_id)   AS article_id,                            -- texto: zero à esquerda (decisão nº 2)
  trim(s.product_code) AS product_code,
  trim(s.prod_name)    AS prod_name,
  s.product_type_no_int AS product_type_no,
  -- regras 2–5: código -1 mantido, nome padronizado
  CASE WHEN s.product_type_no_int = -1 THEN 'desconhecido' ELSE trim(s.product_type_name) END AS product_type_name,
  CASE WHEN trim(s.product_group_name) = 'Unknown' THEN 'desconhecido' ELSE trim(s.product_group_name) END AS product_group_name,
  s.graphical_appearance_no_int AS graphical_appearance_no,
  CASE WHEN s.graphical_appearance_no_int = -1 THEN 'desconhecido' ELSE trim(s.graphical_appearance_name) END AS graphical_appearance_name,
  s.colour_group_code_int AS colour_group_code,
  -- regra 6: Other/Undefined/undefined -> indefinido (separado de -1)
  CASE WHEN s.colour_group_code_int = -1 THEN 'desconhecido'
       WHEN trim(s.colour_group_name) IN ('Other', 'Undefined', 'undefined') THEN 'indefinido'
       ELSE trim(s.colour_group_name) END AS colour_group_name,
  s.perceived_colour_value_id_int AS perceived_colour_value_id,
  CASE WHEN s.perceived_colour_value_id_int = -1 THEN 'desconhecido'
       WHEN trim(s.perceived_colour_value_name) IN ('Other', 'Undefined', 'undefined') THEN 'indefinido'
       ELSE trim(s.perceived_colour_value_name) END AS perceived_colour_value_name,
  s.perceived_colour_master_id_int AS perceived_colour_master_id,
  CASE WHEN s.perceived_colour_master_id_int = -1 THEN 'desconhecido'
       WHEN trim(s.perceived_colour_master_name) IN ('Other', 'Undefined', 'undefined') THEN 'indefinido'
       ELSE trim(s.perceived_colour_master_name) END AS perceived_colour_master_name,
  -- regra 7: agrupar sempre por department_no; rótulo legível = nome · seção
  s.department_no_int AS department_no,
  trim(s.department_name) AS department_name,
  concat(trim(s.department_name), ' · ', trim(s.section_name)) AS departamento_rotulo,
  trim(s.index_code) AS index_code,
  trim(s.index_name) AS index_name,
  s.index_group_no_int AS index_group_no,
  trim(s.index_group_name) AS index_group_name,
  -- regra 8: Ladies Other / Umbrella têm 2 códigos; agrupar sempre pelo código (sem transformação)
  s.section_no_int AS section_no,
  trim(s.section_name) AS section_name,
  s.garment_group_no_int AS garment_group_no,
  trim(s.garment_group_name) AS garment_group_name,              -- 'Unknown' tem código próprio: mantido
  trim(s.detail_desc) AS detail_desc,                            -- regra 9: nulo fica nulo
  s._arquivo_origem,
  current_timestamp() AS _processado_em
FROM hm.silver.articles_stg s CROSS JOIN trava
WHERE s._regra_final IS NULL
  AND trava._ok IS NULL;                                         -- usa a trava (assert_true devolve NULL), para o otimizador não descartá-la

CREATE OR REPLACE TABLE hm.silver.articles_rejected AS
SELECT s.* EXCEPT (product_type_no_int, graphical_appearance_no_int, colour_group_code_int,
                   perceived_colour_value_id_int, perceived_colour_master_id_int, department_no_int,
                   index_group_no_int, section_no_int, garment_group_no_int, _regra, _regra_final),
       s._regra_final AS _regra,
       CASE s._regra_final
         WHEN 'invalid_number' THEN 'código numérico que não converte para INT (decisão nº 11, regra 1)'
         WHEN 'null_key'       THEN 'article_id vazio (decisão nº 11)'
         WHEN 'duplicate_key'  THEN 'article_id repetido: todas as linhas da chave saem (decisão nº 11)'
       END AS _motivo,
       current_timestamp() AS _processado_em
FROM hm.silver.articles_stg s
WHERE s._regra_final IS NOT NULL;

-- ---------------------------------------------------------------------
-- Passo 4 (grava): apagar a passagem (depois da conferência do passo 2 e da final).
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS hm.silver.articles_stg;
