-- Fase 0: estrutura do projeto no Unity Catalog
-- Catálogo hm, uma camada do medalhão por schema, Volume para os CSVs brutos.
-- IF NOT EXISTS: pode rodar de novo sem erro.

CREATE CATALOG IF NOT EXISTS hm;
CREATE SCHEMA IF NOT EXISTS hm.bronze;
CREATE SCHEMA IF NOT EXISTS hm.silver;
CREATE SCHEMA IF NOT EXISTS hm.gold;
CREATE VOLUME IF NOT EXISTS hm.bronze.raw;

-- Conferência dos CSVs enviados ao Volume (antes de virar tabela)
SELECT COUNT(*) AS linhas
FROM read_files('/Volumes/hm/bronze/raw/articles.csv', format => 'csv', header => true);

SELECT COUNT(*) AS linhas
FROM read_files('/Volumes/hm/bronze/raw/customers.csv', format => 'csv', header => true);

SELECT COUNT(*) AS linhas
FROM read_files('/Volumes/hm/bronze/raw/transactions_train.csv', format => 'csv', header => true);
