-- Exportação do painel: só renomeia, arredonda e ordena (sem soma, contagem nem divisão). Fonte indicada abaixo.
-- Fonte: hm.gold.dim_periodo. Arquivo: site/data/periodos.json
SELECT periodo, semanas,
       CAST(data_ini AS STRING) AS data_ini, CAST(data_fim AS STRING) AS data_fim,
       CAST(data_ini_aa AS STRING) AS data_ini_aa, CAST(data_fim_aa AS STRING) AS data_fim_aa
FROM hm.gold.dim_periodo
ORDER BY semanas
