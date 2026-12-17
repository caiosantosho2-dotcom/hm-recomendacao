-- Exportação do painel: só renomeia, arredonda e ordena (sem soma, contagem nem divisão). Fonte indicada abaixo.
-- Fonte: hm.gold.vendas_semana. Arquivo: site/data/vendas_semana.json
SELECT semana, CAST(data_ini AS STRING) AS data_ini, CAST(data_fim AS STRING) AS data_fim, canal,
       CAST(valor_x59000 AS BIGINT) AS valor, pecas, clientes, cestas,
       round(ticket_x59000, 1) AS ticket, round(pecas_por_cesta, 3) AS pecas_por_cesta,
       CAST(valor_x59000_aa AS BIGINT) AS valor_aa, pecas_aa, clientes_aa,
       round(var_valor_aa, 4) AS var_valor_aa, round(var_clientes_aa, 4) AS var_clientes_aa
FROM hm.gold.vendas_semana
ORDER BY semana DESC, canal
