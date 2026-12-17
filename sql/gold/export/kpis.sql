-- Exportação do painel: só renomeia, arredonda e ordena (sem soma, contagem nem divisão). Fonte indicada abaixo.
-- Fonte: hm.gold.kpi_periodo. Arquivo: site/data/kpis.json
SELECT periodo, canal,
       CAST(valor_x59000 AS BIGINT) AS valor, pecas, clientes, cestas,
       round(ticket_x59000, 1) AS ticket, round(pecas_por_cesta, 3) AS pecas_por_cesta,
       round(pecas_por_cliente, 3) AS pecas_por_cliente, round(cestas_por_cliente, 3) AS cestas_por_cliente,
       CAST(valor_x59000_aa AS BIGINT) AS valor_aa, pecas_aa, clientes_aa, cestas_aa,
       round(ticket_x59000_aa, 1) AS ticket_aa, round(pecas_por_cliente_aa, 3) AS pecas_por_cliente_aa,
       round(var_valor_aa, 4) AS var_valor_aa, round(var_pecas_aa, 4) AS var_pecas_aa,
       round(var_clientes_aa, 4) AS var_clientes_aa, round(var_cestas_aa, 4) AS var_cestas_aa,
       round(var_ticket_aa, 4) AS var_ticket_aa, round(part_valor_canal, 4) AS part_valor_canal
FROM hm.gold.kpi_periodo
ORDER BY semanas, canal
