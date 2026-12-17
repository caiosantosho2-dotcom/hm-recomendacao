-- Exportação do painel: só renomeia, arredonda e ordena (sem soma, contagem nem divisão). Fonte indicada abaixo.
-- Fonte: hm.gold.preco_relativo. Arquivo: site/data/preco_semana.json
-- Datas da semana: em vendas_semana.json. Seleção (sem conta): total e grupo nos 3 canais; linha só no canal 'todos'.
SELECT semana, canal, dimensao, item,
       CAST(valor_x59000 AS BIGINT) AS valor, CAST(valor_x59000_abaixo AS BIGINT) AS valor_abaixo,
       round(part_valor_abaixo, 4) AS part_valor_abaixo, round(part_pecas_abaixo, 4) AS part_pecas_abaixo,
       round(desconto_medio_abaixo, 4) AS desconto_medio_abaixo
FROM hm.gold.preco_relativo
WHERE dimensao IN ('total', 'grupo') OR (dimensao = 'linha' AND canal = 'todos')
ORDER BY semana DESC, canal, dimensao, item
