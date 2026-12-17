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

## Gold do painel (fase 3)
Fonte: `hm.silver.transactions` e `hm.silver.articles` (base inteira); SQL em `sql/gold/metrics/`; parâmetros em `config/painel.yaml`; decisões nº 28 a 35. Razões só por `hm.gold.razao(parte, todo)` e `hm.gold.variacao(atual, anterior)` (NULL se o denominador é 0). Frações em 0–1, sem arredondar.

| métrica | definição | fórmula | grão | universo / filtro | janela | unidade | aditividade | onde |
|---|---|---|---|---|---|---|---|---|
| `valor_x59000` | venda em valor relativo (não é moeda) | `sum(preco_x59000 × quantidade)` | linha da tabela | todas as vendas | semana ou período | preço × 59.000 | aditiva | todas |
| `pecas` | peças vendidas | `sum(quantidade)` | idem | idem | idem | peças | aditiva | todas |
| `clientes` | clientes distintos com compra | `count(DISTINCT customer_id)` | semana ou período × canal | idem | idem | clientes | não aditiva | `vendas_semana`, `kpi_periodo` |
| `cestas` | cliente-dia-canal distintos (nº 22) | `count(DISTINCT customer_id, t_dat, canal)` | idem | idem | idem | cestas | aditiva entre canais e semanas | idem |
| `ticket_x59000` | valor por cesta | `razao(valor_x59000, cestas)` | idem | idem | idem | valor relativo | não aditiva | idem |
| `pecas_por_cesta` | peças por cesta | `razao(pecas, cestas)` | idem | idem | idem | peças | não aditiva | idem |
| `pecas_por_cliente` | peças por cliente no recorte (≠ `pecas_por_cliente_dia` da exploração) | `razao(pecas, clientes)` | idem | idem | idem | peças | não aditiva | idem |
| `var_*_aa` | variação contra as mesmas semanas + 52 | `variacao(atual, ano_anterior)` | idem | semanas 0–51 / períodos | idem | fração | não aditiva | idem |
| `part_valor` | participação do item no valor do período-canal | `razao(valor do item, valor do período-canal)` | período × canal × dimensão × item | 5 dimensões (nº 31) | 4/13/26/52 semanas | fração | não aditiva | `mix_departamento` |
| `preco_cheio_x59000` | preço de referência da peça (nº 32) | mediana ponderada de `preco_x59000` nos 28 primeiros dias de venda | peça | peças vendidas | 28 dias desde a 1ª venda | preço × 59.000 | — | `preco_referencia_peca` |
| `part_valor_abaixo` | parcela do valor vendida a ≤ 90% do preço cheio | `razao(valor abaixo, valor)` | semana × canal × dimensão × item | semanas 0–103 | semana | fração | não aditiva | `preco_relativo` |
| `desconto_medio_abaixo` | desconto médio do que vendeu abaixo do preço cheio | `1 − razao(valor abaixo, mesmas peças ao preço cheio)` | idem | vendas abaixo | semana | fração | não aditiva | `preco_relativo` |
| `part_valor_vida` | parcela do valor das 26 semanas de vida vendida em cada semana de vida | `razao(valor da semana de vida, valor das 26 semanas)` | semana de vida × grupo | peças da nº 33 | 26 semanas de vida | fração | não aditiva | `ciclo_vida_peca` |
| `part_artigos_com_venda` | peças lançadas que ainda vendem naquela semana de vida | `razao(peças com venda, peças lançadas)` | idem | idem | idem | fração | não aditiva | `ciclo_vida_peca` |
| `cliente_novo` | sem compra nos 182 dias antes da 1ª compra do mês (= nº 24) | `lag(t_dat)` por cliente | cliente × mês | abr/2019–ago/2020 | mês | — | — | `clientes_novos_recompra` |
| `taxa_recompra_8s` | clientes do mês com outro dia de compra em até 56 dias depois da 1ª compra do mês | `razao(clientes que voltaram, clientes)` | mês × tipo | abr/2019–jun/2020 | mês + 56 dias | fração | não aditiva; clientes é semiaditiva (soma entre tipos, nunca entre meses) | `clientes_novos_recompra` |

**Cobre:** aba 1 (venda, clientes, ticket, peças, contra o ano anterior, canal; novos e recompra), aba 2 (mix e ciclo de vida), aba 3 (abaixo do preço cheio). A aba 4 lê `hm.gold.avaliacao` e `avaliacao_ic` (fase 4).
**Não cobre:** valor em moeda; loja comparável e marca (a base não tem); ano anterior antes de set/2019; cupom ou desconto declarado (só remarcação inferida pelo preço).
