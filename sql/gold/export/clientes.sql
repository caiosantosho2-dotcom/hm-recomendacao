-- Exportação do painel: só renomeia, arredonda e ordena (sem soma, contagem nem divisão). Fonte indicada abaixo.
-- Fonte: hm.gold.clientes_novos_recompra. Arquivo: site/data/clientes.json
SELECT CAST(mes AS STRING) AS mes, tipo_cliente, clientes, clientes_recompra,
       round(part_clientes, 4) AS part_clientes, round(taxa_recompra_8s, 4) AS taxa_recompra_8s
FROM hm.gold.clientes_novos_recompra
ORDER BY mes, tipo_cliente
