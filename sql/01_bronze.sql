-- Fase 1: bronze em Delta
-- Regras: dado como veio, sem correção; todas as colunas como texto
-- (inferColumnTypes => false) para não perder zeros à esquerda do article_id;
-- colunas de controle com _ na frente (origem e data de carga).
-- CREATE OR REPLACE: rodar de novo substitui, não duplica.

CREATE OR REPLACE TABLE hm.bronze.articles AS
SELECT *,
       _metadata.file_path AS _arquivo_origem,
       current_timestamp() AS _carregado_em
FROM read_files('/Volumes/hm/bronze/raw/articles.csv',
                format => 'csv', header => true, inferColumnTypes => false);

CREATE OR REPLACE TABLE hm.bronze.customers AS
SELECT *,
       _metadata.file_path AS _arquivo_origem,
       current_timestamp() AS _carregado_em
FROM read_files('/Volumes/hm/bronze/raw/customers.csv',
                format => 'csv', header => true, inferColumnTypes => false);

CREATE OR REPLACE TABLE hm.bronze.transactions AS
SELECT *,
       _metadata.file_path AS _arquivo_origem,
       current_timestamp() AS _carregado_em
FROM read_files('/Volumes/hm/bronze/raw/transactions_train.csv',
                format => 'csv', header => true, inferColumnTypes => false);

-- Conferência: as contagens devem ser iguais às dos CSVs (00_setup.sql)
SELECT 'articles' AS tabela, COUNT(*) AS linhas FROM hm.bronze.articles
UNION ALL
SELECT 'customers', COUNT(*) FROM hm.bronze.customers
UNION ALL
SELECT 'transactions', COUNT(*) FROM hm.bronze.transactions;

-- Conferência: article_id mantém o zero à esquerda (ex.: 0108775015)
SELECT article_id, prod_name FROM hm.bronze.articles LIMIT 5;
