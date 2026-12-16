-- Exploração, bloco 1: a base está íntegra?
-- Roda na base inteira (contas simples).

-- 1. Período e tamanho
SELECT MIN(t_dat) AS primeira_data,
       MAX(t_dat) AS ultima_data,
       COUNT(*) AS linhas,
       COUNT(DISTINCT customer_id) AS clientes_que_compraram,
       COUNT(DISTINCT article_id) AS pecas_vendidas
FROM hm.bronze.transactions;

-- 2. As tabelas se ligam? Esperado: zero nas duas colunas
SELECT
  SUM(CASE WHEN c.customer_id IS NULL THEN 1 ELSE 0 END) AS transacoes_sem_cliente,
  SUM(CASE WHEN a.article_id IS NULL THEN 1 ELSE 0 END) AS transacoes_sem_peca
FROM hm.bronze.transactions t
LEFT JOIN hm.bronze.customers c ON t.customer_id = c.customer_id
LEFT JOIN hm.bronze.articles a ON t.article_id = a.article_id;

-- 3. Linhas repetidas (mesmo dia, cliente, peça, preço e canal)
-- Provável significado: mais de uma unidade da mesma peça. Não apagar na silver.
SELECT COUNT(*) AS linhas_total,
       COUNT(DISTINCT t_dat, customer_id, article_id, price, sales_channel_id) AS linhas_distintas
FROM hm.bronze.transactions;
