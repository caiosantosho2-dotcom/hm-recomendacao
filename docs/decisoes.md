# Decisões do projeto hm-recomendacao

Registro das decisões tomadas, com o motivo. Decisão nova entra no fim, com data.

| # | Data | Decisão | Motivo |
|---|------|---------|--------|
| 1 | 2026-12-16 | Usar catálogo próprio `hm` no Databricks Free Edition. | O Free Edition permite criar catálogo próprio; separa o projeto do `workspace` padrão. |
| 2 | 2026-12-16 | Bronze com todas as colunas como texto (STRING). | Preserva os zeros à esquerda do `article_id` (ex.: `0108775015`); tipagem fica para a silver. |
| 3 | 2026-12-16 | **Provisória.** Preço tratado como escala transformada: usar preço relativo (preço da transação ÷ maior preço da peça), nunca valor absoluto. Confirmar no perfil da fase 0.5 com mínimo, máximo e mediana do `price`. | O `price` do Kaggle parece normalizado (não é moeda real); a spec mantém "a confirmar" até o perfil. |
| 4 | 2026-12-16 | As 9,4% de linhas repetidas em `transactions` viram a coluna `quantidade` na silver, sem apagar. | Linhas idênticas representam mais de uma unidade na mesma compra; apagar perderia volume. |
| 5 | 2026-12-16 | As skills (perfil, limpeza, validar etc.) ganharão uma referência "modo Databricks". | Hoje elas assumem DuckDB local; aqui o motor é Spark/SQL no Databricks. |
| 6 | 2026-12-16 | O tamanho da amostra será decidido por teste de estabilidade. | Evita escolher um número arbitrário: a amostra cresce até a métrica parar de mudar. |
