# Perfil — H&M bronze (16/12/2026)

> Para que serve: conhecer a base antes de limpar. Só leitura, nada foi alterado.
> Decisão que a base apoia: recomendar 12 peças por cliente para os 7 dias seguintes (MAP@12) e alimentar o painel de varejo.
> Fonte: `hm.bronze.articles`, `hm.bronze.customers` e `hm.bronze.transactions`, todas na versão Delta 0 (16/12/2026) · Consultas: `sql/perfil/articles.sql`, `customers.sql`, `transactions.sql` · Ambiente: Databricks SQL warehouse (Free Edition), via MCP `dbsql` · Gerado com: skill `/perfil` (versão de 16/12/2026).

**Resumo em 5 linhas:** as três tabelas estão íntegras: chaves únicas, 0 duplicatas nos cadastros, 0 dado resgatado, 100% das datas e preços convertem, **0 órfãos** nas vendas e contagens iguais às da spec. O preço é **100% múltiplo de 1/59.000** (escala linear: preço relativo é válido). Os problemas são de significado: códigos `-1`/`Unknown` nas peças, `FN`/`Active` só `1.0` ou vazio, idade faltante concentrada em cadastros incompletos, um `postal_code` com 8,8% dos clientes, 9,36% de linhas de venda repetidas (uma repetida 569 vezes) e ~4% das vendas da semana de teste em peças sem histórico. Saem 17 regras candidatas, 7 perguntas e 1 decisão sobre a amostra.

## 1. Tabelas e grão
| tabela | tipo | linhas | o que é uma linha (grão) | chave | linhas = distintos? | chave nula | duplicatas exatas | `_rescued_data` |
|---|---|---:|---|---|---|---:|---:|---:|
| articles | cadastro | 105.542 | uma peça à venda: um modelo numa cor/variação | `article_id` | 105.542 = 105.542 ✅ | 0 | 0 | 0 |
| customers | cadastro, **estado atual** (sem data) | 1.371.980 | um cliente | `customer_id` | 1.371.980 = 1.371.980 ✅ | 0 | 0 | 0 |
| transactions | **evento** | 31.788.324 | uma unidade de uma peça comprada por um cliente num dia, num canal, a um preço (não há coluna de quantidade) | não há chave: grupo `(t_dat, customer_id, article_id, price, sales_channel_id)` | 28.813.419 distintos (9,36% de linhas repetidas) | 0 | ver seção 4 | 0 |

- `article_id`: 10 dígitos em 100% das linhas (cadastro e vendas), sempre com o zero à esquerda (decisão nº 2 funcionou); começa pelo `product_code` em 100%.
- `customer_id` e `postal_code`: hashes de 64 caracteres em 100% das linhas.

**Conclusão:** grão provado nos cadastros. Em `transactions` a linha é uma unidade vendida, e unidades iguais no mesmo dia viram linhas repetidas: confirma a decisão nº 4 (coluna `quantidade` na silver). `customers` é estado atual: idade e status não são "o valor na data da compra" (pergunta 3).

## 2. Cobertura
| tabela | período | entidades distintas | buracos no tempo |
|---|---|---|---|
| transactions | 2018-09-20 a 2020-09-22 (734 dias, 105 semanas) | 1.362.281 clientes compradores · 104.547 peças vendidas | nenhum: só a semana mais antiga tem 6 dias (a base começa numa quinta) |
| articles | — | 105.542 peças · 47.224 modelos · 299 departamentos · 57 seções · 132 tipos · 50 cores | — |
| customers | — | 1.371.980 clientes · 352.899 códigos postais | — |

- Semana = quarta a terça, contada para trás a partir de 22/09/2020 (semana 0 = teste: 16 a 22/09/2020). Linhas por semana: mínimo 176.816, mediana 286.672, máximo 635.891 (semana 65); clientes por semana: mediana 73.096.
- Semana 0 (teste): 240.311 linhas.
- Canal: `2` = 70,40% das linhas; `1` = 29,60%. Nenhum outro valor.

**Conclusão:** a base cobre dois anos completos, sem buracos: a divisão no tempo da spec (teste, validação, 4 semanas no passado) é viável, e a comparação com o ano anterior existe para o segundo ano.

## 3. Perfil por coluna
### articles (25 colunas, todas texto)
| coluna | tipo inferido | nulos | distintos | faixa | valores estranhos | significado de negócio |
|---|---|---:|---:|---|---|---|
| `article_id` | código (texto, 10 dígitos) | 0 | 105.542 | 0108775015 – 0959461001 | — | a peça vendida; chave |
| `product_code` | código (texto, 7 dígitos) | 0 | 47.224 | 0108775 – 0959461 | — | o modelo; agrupa as cores (fonte C3) |
| `prod_name` | texto | 0 | 45.875 | — | — | nome comercial; repete entre modelos |
| `product_type_no` / `_name` | código / texto | 0 | 132 / 131 | −1 a 762 | `-1` = `Unknown` (121) | tipo de peça |
| `product_group_name` | texto | 0 | 19 | — | `Unknown` (121) | grupo de tipos |
| `graphical_appearance_no` / `_name` | código / texto | 0 | 30 / 30 | −1 a 1010029 | `-1` = `Unknown` (52) | estampa |
| `colour_group_code` / `_name` | código / texto | 0 | 50 / 50 | −1 a 93 | `-1` = `Unknown` (28); `Other` (105) | cor |
| `perceived_colour_value_id` / `_name` | código / texto | 0 | 8 / 8 | −1 a 7 | `-1` = `Unknown` (28); `Undefined` (105) | tom |
| `perceived_colour_master_id` / `_name` | código / texto | 0 | 20 / 20 | −1 a 20 | `-1` = `Unknown` (685); `undefined` (105) | família de cor |
| `department_no` / `_name` | código / texto | 0 | 299 / 250 | 1201 – 9989 | 22 nomes em mais de um código | departamento |
| `index_code` / `index_name` | letra / texto | 0 | 10 / 10 | A – S | — | índice (Ladieswear, Menswear...) |
| `index_group_no` / `_name` | código / texto | 0 | 5 / 5 | 1 – 26 | — | grupo do índice |
| `section_no` / `_name` | código / texto | 0 | 57 / 56 | 2 – 97 | 1 nome em 2 códigos | seção |
| `garment_group_no` / `_name` | código / texto | 0 | 21 / 21 | 1001 – 1025 | `Unknown` (3.873) com código próprio | grupo de roupa |
| `detail_desc` | texto livre | **416** | 43.404 | 11 – 764 caracteres | — | descrição; fora do escopo (sem NLP) |

### customers (7 colunas, todas texto)
| coluna | tipo inferido | nulos | distintos | faixa | valores estranhos | significado de negócio |
|---|---|---:|---:|---|---|---|
| `customer_id` | código (hash 64) | 0 | 1.371.980 | — | — | cliente; chave |
| `FN` | indicador | **895.050 (65,2%)** | 1 | só `1.0` | nenhum `0` | não documentado (provável: recebe notícias de moda) |
| `Active` | indicador | **907.576 (66,2%)** | 1 | só `1.0` | nenhum `0` | não documentado (provável: ativo para comunicação) |
| `club_member_status` | categoria | 6.062 (0,44%) | 3 | ACTIVE 92,75% · PRE-CREATE 6,78% · LEFT CLUB 0,03% | — | situação no clube de fidelidade |
| `fashion_news_frequency` | categoria | 16.009 (1,17%) | 4 | NONE 63,97% · Regularly 34,80% · Monthly 0,06% | `None` (2) ≠ `NONE` | frequência da newsletter |
| `age` | inteiro (texto) | 15.861 (1,16%) | 84 | 16 – 99 | 0 não inteiras; 0 não convertem | idade (de quando? pergunta 3) |
| `postal_code` | código (hash 64) | 0 | 352.899 | — | 1 código com **120.303 clientes** | CEP anonimizado |

### transactions (5 colunas, todas texto)
| coluna | tipo inferido | nulos | distintos | faixa | valores estranhos | significado de negócio |
|---|---|---:|---:|---|---|---|
| `t_dat` | data (100% converte) | 0 | 734 | 2018-09-20 – 2020-09-22 | — | dia da compra |
| `customer_id` | código (hash 64) | 0 | 1.362.281 | — | — | comprador |
| `article_id` | código (texto, 10 dígitos) | 0 | 104.547 | — | — | peça comprada |
| `price` | número (100% converte) | 0 | — | 0,0000169 – 0,5915 | 0 zeros; 0 negativos; **100% múltiplo de 1/59.000** | preço em escala transformada |
| `sales_channel_id` | categoria | 0 | 2 | `1`, `2` | — | canal (qual é loja e qual é online? pergunta 6) |

**Preço por canal** (× 59.000 para leitura; ver seção 4):
| canal | linhas | p1 | p25 | **mediana** | p75 | p99 | máx |
|---|---:|---:|---:|---:|---:|---:|---:|
| 1 | 9.408.462 | 159 | 775 | **1.099** | 1.799 | 3.999 | 31.410 |
| 2 | 22.379.862 | 299 | 999 | **1.499** | 1.999 | 5.999 | 34.900 |
| total | 31.788.324 | 211 | 933 | **1.499** | 1.999 | 5.913 | 34.900 |

**Conclusão:** datas e preços íntegros. O canal 2 vende mais caro (mediana 1.499 contra 1.099) e tem 70% das linhas.

## 4. Valores estranhos e o que significam
- **Preço múltiplo de 1/59.000 em 100% das 31.788.324 linhas.** Multiplicado por 59.000, o preço vira um inteiro com cara de etiqueta: 1.499, 2.999, 999, 5.999. Significado: o preço original foi dividido por uma constante. **Confirma a decisão nº 3**: não é moeda, mas a escala é linear, então o preço relativo (dividir preços entre si) é válido. A moeda e as casas decimais originais são desconhecidas.
- **Preço relativo (preço ÷ maior preço da peça na base inteira):** 50,15% das linhas no maior preço da peça; 42,60% abaixo de 0,9; 24,56% abaixo de 0,7; p5 = 0,40 (a peça vendida a 40% do maior preço). Hipótese: remarcação e promoção. Ressalva: o maior preço usa a base inteira, inclusive datas futuras à venda, e uma peça que subiu de preço parece "remarcada" antes.
- **Linhas repetidas (9,36%):** 26.269.511 grupos aparecem 1 vez; 2.285.073 aparecem 2 vezes; 177.237, 3 vezes; 64.671, de 4 a 5; 16.927, 6 ou mais. **Máximo: 569 linhas idênticas** (mesmo cliente, peça, dia, preço e canal). Hipótese: quantidade levada (decisão nº 4); repetições muito altas parecem compra fora do padrão (atacado, teste, erro) — pergunta 7.
- **Peças sem histórico (início de vida):** nas últimas 12 semanas, de 441 a 1.022 peças têm a primeira venda em cada semana, e elas respondem por 1,84% a 5,54% das linhas da semana. **Semana de teste: 667 peças novas, 3,98% das linhas.** Significado: um teto para as fontes que dependem de histórico; ~4% das compras da semana avaliada são de peças que nenhuma regra baseada no passado consegue recomendar.
- **Códigos `-1` com nome `Unknown` (articles):** 685 peças sem família de cor, 121 sem tipo e grupo, 52 sem estampa, 28 sem cor e sem tom. Código ↔ nome é 1 para 1: `-1` é "sem informação".
- **`Other` (cor) e `Undefined`/`undefined` (tom e família), 105 peças cada:** grafias diferentes de "indefinido". Diferente de `-1`: tem cor, só não classificada.
- **`garment_group_name = Unknown` (3.873 peças, 3,7%):** tem código próprio, é categoria do cadastro. Manter.
- **Nomes de departamento em vários códigos (22 nomes):** `Knitwear` em 11 códigos e 11 seções (3.503 peças), `Trouser` em 7, `Jersey` e `Shorts` em 5. Agrupar pelo nome juntaria coisas diferentes.
- **Hierarquia:** departamento → seção, índice e grupo de roupa: 0 conflitos. Exceções: `Ladies Denim` em 2 grupos de índice (1.101 peças); `Ladies Other` com 2 códigos (4 peças); `Umbrella` com 2 códigos (29 peças).
- **Modelos e cores (fonte C3):** 51% dos 47.224 modelos têm uma variação só; mediana 1, 90% até 4, máximo 75. 315 modelos aparecem em mais de um tipo de peça.
- **`postal_code` com 120.303 clientes (8,77%):** só 15 códigos passam de 100 clientes; 341.957 têm até 10. Hipótese: código-curinga para "sem CEP" (pergunta 4).
- **Idade 16–99:** sem idade impossível. Mediana 32; metade dos clientes entre 24 e 49.
- **Idade faltante não é aleatória:** 1,16% no total, mas 0,49% entre membros ativos, 7,89% em `PRE-CREATE`, 37,71% sem status de clube e 13,83% sem frequência de newsletter.

## 5. Relações entre tabelas
| de → para | chave | órfãos (linhas · chaves) | nunca usados | observação |
|---|---|---|---:|---|
| transactions → customers | `customer_id` | 0 · 0 ✅ | 9.699 clientes sem compra (0,71%) | clientes sem compra só podem receber C0/C1 |
| transactions → articles | `article_id` | 0 · 0 ✅ | 995 peças nunca vendidas (0,94%) | não entram em nenhuma fonte baseada em venda |

**Comportamento do cliente** (amostra de 10% dos clientes compradores, semente `s1`: 135.909 clientes):
| medida | p1 | p25 | **mediana** | p75 | p90 | p99 |
|---|---:|---:|---:|---:|---:|---:|
| dias distintos de compra em 2 anos | 1 | 1 | **3** | 8 | 17 | 45 |
| peças distintas compradas | 1 | 3 | **8** | 24 | 52 | 154 |

- **32,82%** dos clientes compraram num único dia em dois anos.
- **27,76%** compraram a mesma peça em 2 ou mais dias diferentes (recompra: base da fonte C2).

## 6. Comparação com o gabarito
| número | gabarito (spec) | encontrado | diferença | explicação |
|---|---:|---:|---:|---|
| linhas de venda | 31,8 milhões | 31.788.324 | — | bate na precisão da spec |
| período | set/2018 a set/2020 | 2018-09-20 a 2020-09-22 | — | bate |
| peças | 105 mil | 105.542 | — | bate |
| clientes | 1,37 milhão | 1.371.980 | — | bate |
| linhas repetidas | 9,4% (decisão nº 4) | 9,36% | — | bate no arredondamento |

## 7. Teste de estabilidade da amostra (decisão nº 9)
Amostra por cliente com hash (decisão nº 7): 4 tamanhos × 3 sementes, comparados entre si e com a base inteira.

| k | semente | clientes | preço mediana (×59.000) | preço p90 | linhas por cliente | % com recompra | % idade nula |
|---:|---|---:|---:|---:|---:|---:|---:|
| 1% | s1 / s2 / s3 | 13.399 / 13.568 / 13.812 | 1.499 | 2.999 | 23,08 / 23,06 / 22,90 | 27,52 / 27,73 / 28,01 | 1,17 / 1,26 / 1,32 |
| 2% | s1 / s2 / s3 | 27.034 / 27.263 / 27.586 | 1.499 | 2.999 | 23,28 / 23,40 / 23,16 | 27,80 / 27,44 / 28,01 | 1,22 / 1,16 / 1,27 |
| 5% | s1 / s2 / s3 | 68.021 / 68.314 / 68.559 | 1.499 | 2.999 | 23,44 / 23,28 / 23,24 | 27,79 / 27,56 / 27,82 | 1,15 / 1,10 / 1,19 |
| 10% | s1 / s2 / s3 | 135.909 / 136.651 / 136.509 | 1.499 | 2.999 | 23,45 / 23,26 / 23,31 | 27,76 / 27,62 / 27,89 | 1,15 / 1,13 / 1,16 |
| **base inteira** | — | 1.362.281 | **1.499** | **2.999** | **23,33** | **27,71** | **1,16** |

Maior desvio relativo contra a base inteira, entre as 3 sementes:
| medida | 1% | 2% | 5% | 10% |
|---|---:|---:|---:|---:|
| preço mediana e p90 | 0% | 0% | 0% | 0% |
| linhas por cliente | 1,8% | 0,7% | 0,5% | 0,5% |
| % com recompra | 1,1% | 1,1% | 0,5% | 0,6% |
| % idade nula | **13,8%** | **9,5%** | **5,2%** | **2,6%** |

**Conclusão:** preço, linhas por cliente e recompra ficam dentro de 2% já com 1% dos clientes. A % de idade nula **não passa em nenhum tamanho** pelo critério relativo: com uma proporção rara (1,16%), o ruído de amostragem é grande em termos relativos; em diferença absoluta, 10% fica a 0,03 ponto da base inteira. **Escolhido: 10% (decisão nº 10).**

## 8. Vira teste automático (confirmado, não é regra de limpeza)
- `article_id` único, 10 dígitos, começa com `product_code`; `customer_id` único, 64 caracteres.
- 0 duplicatas exatas nos cadastros e 0 `_rescued_data` nas três tabelas.
- `t_dat` e `price` 100% convertíveis; preço > 0; preço múltiplo de 1/59.000; `sales_channel_id` ∈ {1, 2}.
- 0 órfãos de `transactions` para `customers` e `articles`.
- Código ↔ nome 1 para 1 em cor, estampa, tom, família de cor, índice, grupo de índice e grupo de roupa; departamento numa única seção, índice e grupo de roupa.
- Nenhuma semana sem venda além da primeira (6 dias).

## 9. Perguntas e decisões pendentes
Base pública: não há dono do dado. Cada pergunta vira **decisão do Caio**, com a hipótese mais conservadora.
1. Em `FN` e `Active`, o vazio quer dizer "não" ou "não sabemos"? (Não há nenhum `0`.)
2. `fashion_news_frequency` nulo (16.009) é o mesmo que `NONE`?
3. A idade é a de hoje (fim da base) ou a do cadastro? Muda a faixa etária na data de cada compra (fonte C1).
4. O `postal_code` com 120.303 clientes é um código-curinga para "sem CEP"?
5. `Other` / `Undefined` (105 peças) e `-1` / `Unknown` são a mesma coisa para o negócio?
6. Canal `1` e `2`: qual é loja e qual é online? (Hipótese: `2` = online, por ter 70% das linhas e preço maior; sem confirmação, os rótulos ficam "canal 1" e "canal 2".)
7. Repetições muito altas (até 569 linhas iguais): manter como quantidade ou sinalizar acima de um limite?

**Tamanho da amostra — decidido (decisão nº 10):** 10% dos clientes, semente `s1`; proporções abaixo de 5% julgadas por diferença absoluta (até 0,1 ponto). **Preço — decisão nº 3 confirmada.**

## 10. Regras candidatas
> **Aprovadas todas em 17/12/2026 (decisão nº 11)**, com as recomendações da conversa; respostas às perguntas da seção 9 também na decisão nº 11. Entrada do `/limpeza`.

| tabela | coluna | problema | linhas afetadas | % | regra proposta | ação |
|---|---|---|---:|---:|---|---|
| articles | códigos `*_no`, `*_id`, `*_code` | texto que deveria ser código | 0 | 0% | `article_id`, `product_code` ficam texto; demais códigos `INT` com `try_cast`, guarda `invalid_number` | rejeitar (guarda) |
| articles | `perceived_colour_master_*` | `-1` / `Unknown` | 685 | 0,65% | código `-1` mantido; nome padronizado `desconhecido` | manter e sinalizar |
| articles | `product_type_*`, `product_group_name` | `-1` / `Unknown` | 121 | 0,11% | idem | manter e sinalizar |
| articles | `graphical_appearance_*` | `-1` / `Unknown` | 52 | 0,05% | idem | manter e sinalizar |
| articles | `colour_group_*`, `perceived_colour_value_*` | `-1` / `Unknown` | 28 | 0,03% | idem | manter e sinalizar |
| articles | `colour_group_name`, `perceived_colour_*_name` | `Other` / `Undefined` / `undefined` | 105 | 0,10% | padronizar grafia para `indefinido` | corrigir |
| articles | `department_name` | 22 nomes em vários códigos | 22 nomes / 299 códigos | — | agrupar sempre por `department_no`; rótulo = nome + seção | corrigir (rótulo) |
| articles | `section_*`, `product_type_*` | `Ladies Other`, `Umbrella` com 2 códigos | 4 e 29 peças | 0,03% | agrupar pelo código | manter e sinalizar |
| articles | `detail_desc` | nulo | 416 | 0,39% | mantém nulo (fora do escopo) | manter e sinalizar |
| customers | `FN`, `Active` | só `1.0` ou nulo | 895.050 / 907.576 nulos | 65,2% / 66,2% | booleano: `1.0` → verdadeiro; nulo → depende da pergunta 1 | corrigir |
| customers | `fashion_news_frequency` | `None` × `NONE` | 2 | 0,00% | unificar em `NONE`; nulo fica nulo (pergunta 2) | corrigir |
| customers | `age` | nula, faltante não aleatório | 15.861 | 1,16% | faixa etária `não informada`; nunca preencher | manter e sinalizar |
| customers | `postal_code` | um código com 120.303 clientes | 120.303 | 8,77% | sinalizar `cep_suspeito` | manter e sinalizar |
| transactions | `t_dat`, `price` | texto que deveria ser data/número | 0 | 0% | `DATE` e `DOUBLE` com `try_cast`; guardas `invalid_date` / `invalid_number`; preço > 0 | rejeitar (guarda) |
| transactions | todas | linhas repetidas | 2.974.905 linhas a mais | 9,36% | agrupar em `quantidade` (decisão nº 4); nenhuma linha some: soma de `quantidade` = 31.788.324 | corrigir |
| transactions | `quantidade` | repetição extrema (máx. 569) | a medir pelo limite escolhido | — | sinalizar `quantidade_atipica` acima do limite (pergunta 7) | manter e sinalizar |
| transactions | `price` | escala transformada | 31.788.324 | 100% | manter o valor; derivar `preco_relativo` = preço ÷ maior preço da peça **até a data** (sem olhar o futuro) | manter e sinalizar |

**Soma das rejeições propostas por tabela:** articles 0 · customers 0 · transactions 0 (limite do projeto: 1%). Nenhuma linha sai: os problemas são de rótulo, de significado e de forma (repetidas viram quantidade).
