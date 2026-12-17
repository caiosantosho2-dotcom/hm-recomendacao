-- Exportação do painel: só renomeia, arredonda e ordena (sem soma, contagem nem divisão). Fonte indicada abaixo.
-- Fonte: hm.gold.avaliacao_ic (bootstrap por cliente, 200 réplicas, Holm). Arquivo: site/data/recomendacao_ic.json
SELECT periodo, comparacao, metrica, corte, clientes, clientes_semana,
       round(diferenca, 5) AS diferenca, round(ic_inf, 5) AS ic_inf, round(ic_sup, 5) AS ic_sup,
       round(ganho_relativo_pct, 1) AS ganho_relativo_pct,
       CAST(p_boot AS DOUBLE) AS p_boot, CAST(p_holm AS DOUBLE) AS p_holm
FROM hm.gold.avaliacao_ic
ORDER BY periodo, comparacao, metrica, corte
