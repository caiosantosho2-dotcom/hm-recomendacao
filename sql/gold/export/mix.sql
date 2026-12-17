-- Exportação do painel: só renomeia, arredonda e ordena (sem soma, contagem nem divisão). Fonte indicada abaixo.
-- Fonte: hm.gold.mix_departamento. Arquivo: site/data/mix.json
-- Seleção (sem conta): grupo, linha e cor inteiros; departamento e tipo só as 20 primeiras posições.
SELECT periodo, canal, dimensao, item, ranking_valor AS posicao,
       CAST(valor_x59000 AS BIGINT) AS valor, pecas, artigos_vendidos,
       round(part_valor, 4) AS part_valor, round(part_valor_aa, 4) AS part_valor_aa,
       round(var_valor_aa, 4) AS var_valor_aa, round(dif_part_valor_aa, 4) AS dif_part_valor_aa
FROM hm.gold.mix_departamento
WHERE dimensao IN ('grupo', 'linha', 'cor') OR ranking_valor <= 20
ORDER BY periodo, canal, dimensao, ranking_valor
