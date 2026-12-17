-- Exportação do painel: só renomeia, arredonda e ordena (sem soma, contagem nem divisão). Fonte indicada abaixo.
-- Fonte: hm.gold.avaliacao (escopo 'base': semanas 0–5, base inteira). Arquivo: site/data/recomendacao.json
-- taxa_acerto e cobertura vêm da fase 4 em % (0–100); map12 em fração.
SELECT semana, lista, corte, clientes,
       round(map12, 5) AS map12, round(taxa_acerto, 4) AS taxa_acerto, round(cobertura_a, 4) AS cobertura
FROM hm.gold.avaliacao
WHERE escopo = 'base'
ORDER BY semana, corte, lista
