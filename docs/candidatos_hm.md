# Fase 4 — candidatas e ordem O0 (17/12/2026)

> Fonte: `hm.gold.rotulos_semana`, `candidatos_semana`, `listas_semana`, `ap_cliente`, `avaliacao`, `avaliacao_ic` (gravadas em 17/12/2026 a partir de `hm.silver.*`). SQL: `sql/gold/01…06`. Parâmetros: `config/candidatos.yaml`. MLflow: experimento `/Shared/hm-recomendacao/fase4_candidatos` (7 execuções, uma por lista).
> Universo: **base inteira**, todos os clientes que compraram em cada semana avaliada (como na competição). Semana 0 = teste final (16–22/09/2020); semana 1 = validação; semanas 2–5 = teste no passado.

## 1. Decisão e resposta curta
**Pergunta de negócio:** quanto a mais acertamos com uma lista própria de 12 peças por cliente, em vez das 12 mais vendidas da semana?

**Resposta (semana 0, 68.984 clientes):**
- O MAP@12 passa de **0,0087 para 0,0257** (×2,9).
- A taxa de acerto (cliente com pelo menos 1 peça certa entre as 12) passa de **6,4% para 9,6%**: +3,2 pontos [IC 95%: +2,9; +3,4], ou seja, ~50% mais clientes acertados.

## 2. Como as listas foram montadas
| lista | o que é |
|---|---|
| C0 (régua) | 12 mais vendidas da semana anterior, iguais para todos |
| C1 | 12 mais vendidas da semana anterior na faixa etária (16–24, 25–34, 35–44, 45–54, 55+; sem idade = C0) |
| C2 | recompra: peças do próprio cliente nas 26 semanas antes, mais recente primeiro |
| C3 | outras cores dos modelos comprados nas 12 semanas antes, por popularidade |
| C4 | parceiros (mesmo cliente-dia, 4 semanas) das peças do cliente das 4 semanas antes |
| **O0a** | união C2 → C3 → C4 → C1, cortada em 12 (escolhida na semana 1, decisão nº 27) |
| O0b | variação C2 → C1 → C3 → C4 (referência) |

Candidatas por cliente da união (opção A, decisão nº 20): média 114,5 na semana 1 da amostra (exploração: 116).

## 3. Resultados por semana (base inteira, todos os compradores)
**MAP@12**
| semana | clientes | C0 | C1 | C2 | C3 | C4 | **O0a** | O0b | cobertura das candidatas |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 0 (teste) | 68.984 | 0,00875 | 0,00952 | 0,02243 | 0,01987 | 0,00951 | **0,02572** | 0,02503 | 13,52% |
| 1 (validação) | 72.019 | 0,00660 | 0,00754 | 0,02202 | 0,01907 | 0,00937 | **0,02509** | 0,02435 | 12,52% |
| 2 | 75.822 | 0,00673 | 0,00917 | 0,02007 | 0,01835 | 0,00866 | **0,02332** | 0,02274 | 12,73% |
| 3 | 80.253 | 0,00683 | 0,00848 | 0,01720 | 0,01562 | 0,00737 | **0,02000** | 0,01961 | 12,13% |
| 4 | 72.035 | 0,00787 | 0,00886 | 0,01896 | 0,01628 | 0,00896 | **0,02180** | 0,02113 | 12,22% |
| 5 | 71.094 | 0,00317 | 0,00498 | 0,02065 | 0,01635 | 0,00973 | **0,02327** | 0,02235 | 11,89% |

**Taxa de acerto (%)**
| semana | C0 | C1 | C2 | C3 | C4 | **O0a** |
|---:|---:|---:|---:|---:|---:|---:|
| 0 | 6,43 | 6,88 | 6,91 | 7,98 | 4,68 | **9,62** |
| 1 | 5,65 | 6,24 | 6,97 | 7,97 | 4,56 | **9,58** |
| 2 | 6,43 | 6,97 | 6,49 | 7,50 | 4,32 | **9,24** |
| 3 | 5,81 | 6,70 | 5,89 | 6,76 | 3,69 | **8,52** |
| 4 | 5,62 | 5,94 | 6,72 | 7,48 | 4,37 | **9,08** |
| 5 | 2,73 | 4,01 | 7,30 | 7,95 | 4,83 | **9,50** |

- A O0a é a melhor lista nas **6 de 6 semanas**, e a O0b fica em segundo em todas: a escolha feita na validação se manteve no teste.
- A semana 5 tem a C0 muito abaixo das outras (0,0032). As listas pessoais quase não mudam nela, então o problema é da popularidade da semana anterior, que não se repetiu. Não investigado aqui.

## 4. Comparações com margem de erro
Bootstrap de Poisson por cliente, 200 réplicas, pareado (o mesmo peso para o cliente em todas as listas). Holm sobre as 6 comparações de cada período. Com 200 réplicas, "p < 0,005" é o menor valor informável.

| período | comparação | corte | clientes | diferença | IC 95% | ganho relativo | p (Holm) |
|---|---|---|---:|---:|---|---:|---|
| semana 0 | O0a − C0, MAP@12 | total | 68.984 | +0,0170 | [+0,0160; +0,0179] | +194% | < 0,03 |
| semana 0 | O0a − C0, acerto (pp) | total | 68.984 | +3,19 | [+2,89; +3,44] | +50% | < 0,03 |
| semana 0 | O0a − C0, MAP@12 | novo | 11.988 | +0,0010 | [+0,0004; +0,0014] | +12% | < 0,03 |
| semana 0 | O0a − C0, MAP@12 | recorrente | 56.996 | +0,0203 | [+0,0191; +0,0214] | +228% | < 0,03 |
| semana 0 | C1 − C0, MAP@12 | total | 68.984 | +0,0008 | [+0,0005; +0,0011] | +9% | < 0,03 |
| semana 0 | O0a − C2, MAP@12 | total | 68.984 | +0,0033 | [+0,0030; +0,0035] | — | < 0,03 |
| semanas 2–5 | O0a − C0, MAP@12 | total | 234.989 | +0,0159 | [+0,0155; +0,0162] | +256% | < 0,03 |
| semanas 2–5 | O0a − C0, acerto (pp) | total | 234.989 | +3,88 | [+3,77; +4,01] | +75% | < 0,03 |
| semanas 2–5 | O0a − C0, MAP@12 | novo | 47.904 | +0,0023 | [+0,0019; +0,0028] | +40% | < 0,03 |
| semanas 2–5 | O0a − C0, MAP@12 | recorrente | 191.297 | +0,0184 | [+0,0180; +0,0189] | +296% | < 0,03 |
| semanas 2–5 | C1 − C0, MAP@12 | total | 234.989 | +0,0017 | [+0,0016; +0,0019] | +28% | < 0,03 |
| semanas 2–5 | O0a − C2, MAP@12 | total | 234.989 | +0,0029 | [+0,0028; +0,0030] | — | < 0,03 |

**Como ler:**
- Todos os intervalos ficam inteiros acima de zero: as diferenças não são ruído.
- O ganho vem quase todo do **cliente recorrente**, cujo histórico alimenta C2, C3 e C4.
- O cliente **novo** (sem compra em 26 semanas) recebe na prática a C1, e o ganho dele é pequeno: +12% na semana 0.
- A união acrescenta ~15% sobre a recompra sozinha (O0a − C2).

**Por canal (semana 0):**

| canal | clientes | MAP@12 C0 | MAP@12 O0a | acerto C0 | acerto O0a | cobertura |
|---|---:|---:|---:|---:|---:|---:|
| só canal 1 | 27.455 | 0,0096 | 0,0153 | 4,2% | 5,7% | 10,1% |
| só canal 2 | 39.065 | 0,0079 | 0,0335 | 7,6% | 12,1% | 15,0% |
| os dois | 2.464 | 0,0126 | 0,0196 | 12,9% | 14,6% | 15,4% |

## 5. Conferências
| verificação | esperado | obtido | status |
|---|---|---|---|
| unidades dos rótulos = silver, semanas 0–5 | 240.311 · 255.241 · 264.657 · 283.181 · 256.644 · 265.211 | iguais | ✅ |
| clientes avaliados = compradores da semana | 68.984 na semana 0 | 68.984 | ✅ |
| fórmula do AP@12 em 6 casos montados à mão | 1 · 0,5 · 0,1667 · 0,8333 · 0 · 0,0833 | iguais (< 1e-9) | ✅ |
| vazamento: recompra sem compra anterior à semana | 0 | 0 | ✅ |
| vazamento: 1ª da C0 = mais vendida da semana anterior | 6 de 6 | 6 de 6 | ✅ |
| MAP@12 por outro caminho (arrays, sem janela), C0 e O0a × 6 semanas | igual | diferença máx. 4e-17 | ✅ |
| MLflow = gold | MAP@12 da semana 0 das 7 listas | iguais | ✅ |

## 6. E daí?
- **Conclusão:** uma lista própria de 12 peças, feita só com regras simples (recompra, outras cores, pares e popularidade por idade), acerta pelo menos 1 peça para **~50% mais clientes** do que as 12 mais vendidas, e triplica o MAP@12.
- **Ação:** usar a O0a como a régua que o ordenador O1 (LightGBM) precisa vencer na fase 6. Para o cliente novo, a C1 é o que existe hoje; é ali que um ordenador ou outra fonte tem mais espaço.
- **Impacto, com faixa:** na semana 0, 3,2 pp mais clientes com acerto (cenário pessimista: +2,9 pp, o limite inferior do IC). Em 68.984 compradores da semana, são de ~2.000 a ~2.400 clientes a mais com pelo menos uma recomendação certa (limites do IC: 2,89% e 3,44%).
- **Limitações:**
  - Acertar não é causar: a medida é "a peça estava na lista e foi comprada"; não mostra que a lista **fez** o cliente comprar. Isso exigiria um teste A/B.
  - O teto é a cobertura das candidatas (~12–13,5%): o ordenador só reordena o que está ali.
  - A semana 5 mostra a C0 instável. A margem de erro está calculada para os clientes de uma semana; uma semana atípica de calendário não entra nela.
  - O MAP@12 está calculado só com quem comprou na semana, como na competição.
