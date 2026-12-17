# Dicionário de métricas — hm-recomendacao

> Uma definição por métrica. Antes de criar uma nova, procurar aqui um homônimo.
> Fonte: `hm.silver.*` (limpeza de 17/12/2026, `docs/limpeza_hm.md`).

## Convenções
- **Semana:** `floor(datediff(DATE'2020-09-22', t_dat) / 7)`. Semana 0 = 16 a 22/09/2020 (quarta a terça); números maiores são mais antigos.
- **Amostra:** clientes com `pmod(xxhash64(concat(customer_id, ':', 's1')), 1000) < 100` (10%, decisões nº 10 e 19).
- **"Antes da semana w":** semanas `w+1` a `w+N` (N semanas imediatamente anteriores). Nada da semana `w` entra na construção das candidatas.

## Exploração das fontes de candidatas
| métrica | definição | fórmula | grão | universo / filtro | janela | unidade | onde |
|---|---|---|---|---|---|---|---|
| `compra_alvo` | par distinto (cliente, peça) comprado na semana de referência; quantidade não importa | `SELECT DISTINCT customer_id, article_id` da semana `w` | cliente × peça × semana | clientes da amostra | semana `w` ∈ 6–13 | pares | `sql/exploracao/*` |
| `cobertura` | % das compras-alvo que estão entre as candidatas de uma fonte, construídas só com dados antes de `w` | `100 × pares cobertos / compras_alvo` | semana | compras-alvo | candidatas: N semanas antes de `w` | % | `sql/exploracao/e2…e8` |
| `candidatas_por_cliente` | nº de peças distintas que a fonte gera para um cliente | `count(DISTINCT article_id)` por cliente | cliente × semana | compradores da semana `w` na amostra | idem | peças (mediana e p90) | `sql/exploracao/e2…e8` |
| `comprador_recorrente_N` | comprador da semana `w` com alguma compra nas N semanas antes de `w` | `100 × compradores com compra em w+1..w+N / compradores de w` | cliente × semana | compradores da semana `w` na amostra | N | % | `sql/exploracao/e1` |
| `teto_pecas_novas` | % das compras-alvo de peças sem nenhuma venda (base inteira) antes de `w` | `100 × pares de peça sem venda anterior / compras_alvo` | semana | compras-alvo | todo o histórico antes de `w` | % | `sql/exploracao/e4` |
| `popularidade` | unidades vendidas da peça (soma de `quantidade`), base inteira, nas L semanas antes de `w`; posição 1 = mais vendida, empate desempatado pelo `article_id` | `row_number() OVER (ORDER BY sum(quantidade) DESC, article_id)` | peça × semana | base inteira | L semanas antes de `w` | posição | `sql/exploracao/e4…e6` |
| `pecas_por_cliente_dia` | peças distintas que um cliente comprou num dia, num canal | `count(DISTINCT article_id)` por cliente, dia, canal | cliente × dia × canal | amostra | semanas 6–13 | peças | `sql/exploracao/e9` |
