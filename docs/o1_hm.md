# Ordenador O1 (LightGBM) — hm-recomendacao (fase 6)

> Base inteira, semanas de teste 0 (16–22/09/2020) e 2 a 5. Gravado em 17/12/2026.
> SQL: `sql/gold/o1/01…03`; treino: `notebooks/04_recomendacao/treinar_o1.py` (Job serverless); parâmetros: `config/o1.yaml`;
> MLflow: `/Shared/hm-recomendacao/fase6_o1`; decisões nº 40 a 44. Avaliação pela mesma conta da fase 4 (`04_avaliacao.sql`, `05_bootstrap.sql`).

## Decisão que apoia
Vale trocar a ordem por regra (O0a) por um modelo de ranking? O O1 reordena **as mesmas candidatas**, então o teto continua a cobertura (13,5% das compras da semana 0). Régua: a O0a. Critério da spec: ganhar com margem de erro, ou documentar o resultado negativo.

## Como foi feito
- **Variáveis** (`hm.gold.features_semana`, 29 colunas, todas com semanas > w):
  - de onde veio a peça: posição em C0–C4 e número de fontes;
  - cliente × peça: compras em 4, 12 e 26 semanas, semanas desde a última compra, compras do mesmo modelo;
  - cliente: atividade em 26 semanas, semanas desde a última compra, % online, peso do grupo e da linha da peça nas compras dele, idade;
  - peça: vendas e clientes na semana anterior, vendas em 4 e 26 semanas, tendência, preço contra o máximo em 26 semanas, idade da peça, categorias.
- **Semanas de treino:** candidatas e rótulos das semanas 6–8 acrescentados às tabelas da fase 4, com o mesmo SQL. O hash das semanas 0–5 ficou idêntico.
- **Ajuste:** feito uma vez, com grade de 6 combinações (folhas 31/63/127 × mínimo por folha 50/200). Treino nas semanas 2–4 e validação na semana 1, na amostra s1.
  - Escolhido: 127 folhas, 200 por folha, 79 rodadas.
  - MAP@12 na validação: 0,0314. A O0a fez 0,0248 na mesma amostra e semana.
- **Teste:** para cada semana w, um modelo treinado em w+1 a w+3, na amostra (2,6 a 2,8 milhões de linhas), com os parâmetros fixos. Ele pontua a base inteira da semana w (7,7 a 9,4 milhões de linhas) em Spark.

## Resultado (MAP@12, base inteira, todos os compradores)
| semana | clientes | O1 | O0a | C0 | acerto O1 | acerto O0a |
|---|---:|---:|---:|---:|---:|---:|
| 0 (teste final) | 68.984 | **0,0304** | 0,0257 | 0,0087 | 12,7% | 9,6% |
| 2 | 75.822 | **0,0293** | 0,0233 | 0,0067 | 12,8% | 9,2% |
| 3 | 80.253 | **0,0250** | 0,0200 | 0,0068 | 11,3% | 8,5% |
| 4 | 72.035 | **0,0244** | 0,0218 | 0,0079 | 10,6% | 9,1% |
| 5 | 71.094 | **0,0262** | 0,0233 | 0,0032 | 10,9% | 9,5% |

**Margem de erro** (bootstrap por cliente, 200 réplicas). A correção de Holm agora cobre 10 comparações por período.

| período | O1 − O0a | corte | diferença | IC 95% | ganho relativo | p Holm |
|---|---|---|---:|---|---:|---:|
| semana 0 | MAP@12 | total | +0,0046 | [+0,0040; +0,0053] | **+18%** | < 0,005 |
| semana 0 | acerto | total | +3,1 p.p. | [+2,9; +3,3] | +32% | < 0,005 |
| semana 0 | MAP@12 | recorrente | +0,0058 | [+0,0051; +0,0065] | +20% | < 0,005 |
| semana 0 | MAP@12 | novo | −0,0009 | [−0,0022; +0,0002] | −11% | 0,16 |
| semanas 2–5 | MAP@12 | total | +0,0042 | [+0,0039; +0,0044] | **+19%** | < 0,005 |
| semanas 2–5 | acerto | total | +2,3 p.p. | [+2,3; +2,4] | +26% | < 0,005 |
| semanas 2–5 | MAP@12 | recorrente | +0,0052 | [+0,0049; +0,0055] | +21% | < 0,005 |
| semanas 2–5 | MAP@12 | novo | −0,0013 | [−0,0019; −0,0008] | **−15%** | < 0,005 |

As comparações da fase 4 (O0a − C0 etc.) não mudaram: mesmos pesos de bootstrap e mesma estimativa. Só a família de Holm cresceu, e todas continuam abaixo de 0,005.

**O que mais pesa no modelo** (ganho, modelo da semana 0):
1. Semanas desde que o cliente comprou a peça: 10%.
2. Tipo de peça: 8%.
3. Vendas da peça na semana anterior: 7%.
4. Idade da peça: 6%.
5. Peso da linha da peça nas compras do cliente: 5%.
6. Posição na fonte "outra cor": 5%.

## Conferência e testes (uma vez, no fim)
| teste | resultado |
|---|---|
| T1 vazamento: menor distância de qualquer variável de tempo à semana avaliada | 1 semana; idade mínima 1 dia ✅ |
| T2 vendas da peça na semana anterior, por datas direto da silver (semana 0) | 51.852 peças, 0 diferentes ✅ |
| T3 positivos da semana 0 por datas | 28.950 = 28.950 ✅ |
| T4 lista O1 com 12 peças para todo comprador | 368.188 compradores, 0 fora ✅ |
| T5 MAP@12 do O1 por um segundo caminho (arrays) | 5 semanas, maior diferença 7e-17 ✅ |
| Fase 4 intacta: avaliação das listas antigas antes × depois (histórico Delta) | 252 linhas, maior diferença 3e-17 (ruído de soma em DOUBLE) ✅ |
| Reprodutibilidade: segunda rodada do Job, mesma semente (hash dos scores com 10 casas) | 43.626.397 linhas, hash idêntico ✅ |
| MLflow: 6 execuções do treino (ajuste + 5 semanas) e "O1 avaliação" com o MAP@12 oficial | ✅ |
| Painel: exportação de novo, conferência contra a gold (26.695 valores) e ensaio das abas (480 casos) | 0 diferenças, 0 falhas ✅ |

## E daí?
- **Conclusão:** o modelo O1 acerta mais que a lista por regra: +18% de MAP@12 no teste final e +19% nas semanas 2 a 5, com o intervalo inteiro acima de zero. Somado ao ganho da fase 4, a lista do modelo tem MAP@12 3,5 vezes o das 12 mais vendidas (0,0304 contra 0,0087).
- **Impacto, no limite inferior:** +2,9 p.p. de clientes com pelo menos 1 peça certa na semana 0. São cerca de 2.000 clientes a mais, entre 68.984, além do ganho da O0a.
- **Resultado contrário ao esperado:** para os **clientes novos** o modelo é pior que a regra (−15% nas semanas 2 a 5). Hipótese, não testada: para eles quase todas as variáveis de cliente ficam vazias, e o modelo, treinado sobretudo com recorrentes (cerca de 80% dos compradores), ordena pior a lista da faixa etária do que a ordem de popularidade.
- **Limitações:**
  - Mesmo teto de cobertura (13,5%).
  - Treino numa amostra de 10%.
  - Parâmetros escolhidos numa semana só.
  - Associação, não causa: o efeito de mandar a lista só se mede com grupo de controle.
