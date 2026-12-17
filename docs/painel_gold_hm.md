# Gold do painel — hm-recomendacao (fase 3)

> Fonte: `hm.silver.transactions` e `hm.silver.articles` (limpeza de 17/12/2026), base inteira, 20/09/2018 a 22/09/2020.
> Tabelas gravadas em `hm.gold` em 17/12/2026 por `sql/gold/metrics/00…08`; conferência em `sql/gold/metrics/90_conferencia.sql`.
> Definições em `docs/metricas.md` (seção "Gold do painel"); decisões nº 28 a 35. "Valor" é sempre valor relativo (preço × 59.000), não moeda.

## O que foi gravado
| tabela | grão | linhas | aba |
|---|---|---:|---|
| `dim_periodo` | período (últimas 4, 13, 26, 52 semanas + ano anterior) | 4 | todas |
| `vendas_semana` | semana (0–103) × canal | 307 | 1 |
| `kpi_periodo` | período × canal | 12 | 1 |
| `mix_departamento` | período × canal × dimensão × item | 5.332 | 2 |
| `preco_referencia_peca` | peça | 104.547 | apoio (3 e 2) |
| `preco_relativo` | semana × canal × dimensão × item | 8.272 | 3 |
| `ciclo_vida_peca` | semana de vida × grupo | 156 | 2 |
| `clientes_novos_recompra` | mês × tipo de cliente | 51 | 1 |

Grão único em todas (linhas = chaves distintas). `vendas_semana` tem 307 e não 312 linhas porque **o canal 1 não vendeu nada nas semanas 21 a 25 (25/03 a 28/04/2020)**: é o fechamento das lojas na pandemia. Essa é a melhor evidência de que o canal 1 é a loja e o canal 2 o online (decisão nº 31).

## Principais números
**Últimas 52 semanas (25/09/2019 a 22/09/2020) contra as 52 anteriores** (`kpi_periodo`):

| canal | parcela do valor | var. valor | var. clientes | var. ticket |
|---|---:|---:|---:|---:|
| todos | 100% | −9,0% | −1,0% | −2,6% |
| canal 1 | 22,9% | −19,1% | −9,5% | −2,5% |
| canal 2 | 77,1% | −5,5% | +6,5% | −6,6% |

Nas últimas 4 semanas o quadro vira: valor +9,4%, clientes +9,9%, com o canal 1 em +15,1%. O ticket do canal 2 é o dobro do canal 1 (7.689 contra 3.695 nas últimas 4 semanas): mais peças por cesta (3,6 contra 2,4).

**Mix, últimas 52 semanas** (`mix_departamento`): Ladieswear faz 67% do valor, Divided 21%, Menswear 6%, Sport 4%, Baby/Children 1,5% (−62% contra o ano anterior). Por cor, preto faz 35% do valor; bege é a que mais ganhou participação (+2,2 pp).

**Preço e remarcação, últimas 52 semanas** (`preco_relativo`): **32% do valor** foi vendido a 90% ou menos do preço cheio, com desconto médio de 36% nessas vendas. A semana varia de 12% a 73%. O pico é a semana 42 (27/11 a 03/12/2019, Black Friday) em todos os grupos. Ladieswear remarca mais (33%), Sport menos (25%).

**Ciclo de vida** (`ciclo_vida_peca`, 50.657 peças lançadas): a peça faz 29% da venda das 26 semanas no 1º mês e metade até a 7ª semana. Na semana 25, só 40% das peças ainda vendem, e 54% das peças vendidas já estão abaixo do preço cheio (17% na semana do lançamento).

**Clientes novos e recompra** (`clientes_novos_recompra`, abr/2019 a ago/2020): em média, 22% dos clientes de cada mês são novos (de 18% a 31%). Voltam a comprar em até 8 semanas 32% dos novos, contra 66% dos recorrentes.

## Conferência por outro caminho
SQL próprio direto da silver, por datas (não pelo índice de semana) e sem as funções da gold.

| # | checagem | esperado | obtido | status |
|---|---|---|---|---|
| C1 | `vendas_semana` + semana 104 = gabarito da limpeza | 52.194.112.469 · 31.788.324 peças | igual | ✅ |
| C2 | canal 1 + canal 2 = todos (valor, peças, cestas) | 0 semanas diferentes | 0 | ✅ |
| C3 | clientes, cestas e valor de 52 semanas e do ano anterior | 992.532 · 4.397.668 · 1.002.318 | igual | ✅ |
| C4 | cada dimensão do mix soma o valor do `kpi_periodo`; participações somam 1 | 0 recortes · desvio < 1e-9 | 0 · 8,9e-16 | ✅ |
| C5 | valor das 21 linhas nas últimas 4 semanas | 21 iguais | 21 | ✅ |
| C6 | toda peça tem preço cheio, entre o menor e o maior preço da janela | 104.547 · 0 fora | 104.547 · 0 | ✅ |
| C7 | parcela abaixo do preço cheio na semana 0 | 0,116187 | 0,116187 | ✅ |
| C8 | peças lançadas no ciclo de vida; curva soma 1 | 50.657 · 1 | 50.657 · 1 | ✅ |
| C9 | novos e novos que voltaram em jun/2020 (EXISTS em vez de lag/lead) | 75.621 · 28.147 | igual | ✅ |

**Testes (uma vez, no fim):** funções com 8 casos feitos à mão, incluindo divisão por zero e nulo (8/8); nenhum `/` fora de comentário nos SQL `01…08` (0 em 8 arquivos); duas rodadas de `vendas_semana`, `mix_departamento` e `clientes_novos_recompra` com hash idêntico.

## E daí?
- **Conclusão:** a gold do painel está pronta e bate com a silver por outro caminho em todas as 9 checagens. O painel pode ser montado sem nenhuma conta nova.
- **O que o painel vai contar:** o online (canal 2) segurou o ano da pandemia (+6,5% de clientes enquanto a loja perdia 9,5%). Um terço do valor sai remarcado e a remarcação cresce com a idade da peça: dado útil para a aba de preço e para o gestor.
- **Limitações:**
  - Valor não é moeda.
  - O canal é inferido.
  - O ano anterior só existe a partir de set/2019.
  - O preço cheio de peças que já vendiam no início da base foi medido no meio da vida (marcadas em `vendia_no_inicio_base`); o efeito delas nas semanas recentes não foi medido.
  - "Abaixo do preço cheio" é remarcação inferida, não desconto declarado.
- **Pendências:**
  - A queda de 62% de Baby/Children não foi investigada.
  - A exportação dos JSON com contrato fica para a fase 5 (decisão nº 35).
