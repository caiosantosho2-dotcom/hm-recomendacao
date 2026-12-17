-- Exportação do painel: só renomeia, arredonda e ordena (sem soma, contagem nem divisão). Fonte indicada abaixo.
-- Fonte: hm.gold.ciclo_vida_peca. Arquivo: site/data/ciclo_vida.json
SELECT CAST(semana_vida AS INT) AS semana_vida, dimensao, item, artigos_lancados, artigos_com_venda,
       CAST(valor_x59000 AS BIGINT) AS valor, pecas, pecas_abaixo,
       round(part_artigos_com_venda, 4) AS part_artigos_com_venda,
       round(part_valor_vida, 4) AS part_valor_vida, round(part_valor_vida_acum, 4) AS part_valor_vida_acum,
       round(part_pecas_abaixo, 4) AS part_pecas_abaixo
FROM hm.gold.ciclo_vida_peca
ORDER BY dimensao DESC, item, semana_vida
