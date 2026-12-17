# Exploração — fontes de candidatas (17/12/2026)

> **Status: concluída (17/12/2026).** Caio escolheu a opção A e as faixas A (decisões nº 20 a 22).
> Fonte: `hm.silver.transactions`, `articles`, `customers` (limpeza de 17/12/2026, `docs/limpeza_hm.md`). Consultas: `sql/exploracao/e1…e9`. Parâmetros: `config/exploracao.yaml`. Métricas: `docs/metricas.md`.
> Universo: clientes da amostra de 10% (semente `s1`) que compraram em cada semana de referência **6 a 13** (17/06 a 11/08/2020); semanas 0–5 lacradas (decisão nº 17). Popularidade e pares na base inteira (decisão nº 19). Cada número = média das 8 semanas, com [mínimo – máximo] (decisão nº 18).

## 1. Decisão
| item | resposta |
|---|---|
| Pergunta | Como configurar as fontes C0–C5: semanas de histórico e número de candidatas por cliente? |
| Quem decide | Caio |
| O que muda | janela de cada fonte, número de candidatas, quais fontes entram na fase 4 |
| Restrição | mais candidatas = mais cobertura, mas mais custo (warehouse 2X-Small) e mais trabalho para o ordenador |

**Fora do escopo:** MAP@12 e ordem (fase 4); métricas do painel (fase 3), exceto o sentido de "cesta".

**Como ler "cobertura":** de cada 100 pares (cliente, peça) comprados na semana, quantos estavam na lista de candidatas montada só com o passado. Peça fora das candidatas nenhum modelo recupera.

## 2. Universo (E1)
Compradores por semana na amostra: 7.427 a 12.274 (258.545 compras-alvo nas 8 semanas, 42.956 clientes distintos).

| comprou nas N semanas antes? | N = 1 | 2 | 4 | 8 | 12 | 26 | 52 | nunca comprou antes |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| % dos compradores da semana | 20,8 [16,8–25,8] | 32,9 [28,4–40,1] | 49,2 [44,3–53,7] | 64,8 [58,4–67,8] | 71,5 [66,7–74,2] | 83,2 [82,1–84,0] | 90,4 [90,0–91,1] | 6,8 [6,3–7,4] |

- Metade dos compradores não comprou nada nas 4 semanas anteriores; 1 em cada 6 não comprou nas 26.
- **Sem histórico:** 6,8% dos compradores; 9,3% entre quem comprou só no canal 2, contra 4,2% só no canal 1.
- **Peças estreantes** (sem nenhuma venda antes da semana): 2,14% [1,65–2,84] das compras-alvo. Teto que nenhuma fonte baseada em histórico alcança.

**Conclusão:** só ~1 em cada 2 compradores tem histórico recente; para a outra metade, a lista depende de popularidade (C0/C1) ou de histórico longo.

## 3. Cada fonte sozinha
### C2 — recompra (E2)
| N semanas | 1 | 2 | 3 | 4 | 6 | 8 | 12 | 26 | 52 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| cobertura % | 1,25 | 1,60 | 1,82 | 1,99 | 2,25 | 2,40 | 2,63 | 3,03 | 3,37 |
| candidatas, média | 0,8 | 1,5 | 2,2 | 2,9 | 4,3 | 5,4 | 7,3 | 13,1 | 25,1 |

- Conferido por outro caminho (datas, não semanas): semana 6, 52 semanas = 3,17% (faixa da E2: 2,85–4,21).
- **Baixa cobertura, mas altíssimo rendimento:** com 7 candidatas cobre 2,6%; a C0 precisa de ~50 para cobrir 3,6%.

### C3 — outra cor do mesmo modelo (E3, somada à C2)
| N semanas | 1 | 2 | 4 | 8 | 12 | 26 | 52 |
|---|---:|---:|---:|---:|---:|---:|---:|
| C2 + C3, cobertura % | 1,97 | 2,65 | 3,58 | 4,64 | 5,33 | 6,47 | 7,55 |
| candidatas, média | 4,9 | 9,0 | 17,2 | 31,8 | 43,5 | 79,1 | 150,8 |

A C3 dobra a cobertura da recompra, mas cada modelo traz todas as cores do catálogo.

### C0 — mais vendidas, iguais para todos (E4)
| K | 12 | 50 | 100 | 200 | 500 |
|---|---:|---:|---:|---:|---:|
| popularidade de 1 semana, cobertura % | 0,96 [0,58–1,30] | 3,57 | 6,28 | 10,75 | 20,91 |
| de 2 semanas | 1,10 | 3,56 | 6,18 | 10,49 | 20,18 |
| de 4 semanas | 1,00 | 3,48 | 5,95 | 10,04 | 19,48 |

Janela de 1 semana empata ou ganha a partir de K = 50. **A C0 é a régua.**

### C1 — mais vendidas na faixa etária (E5)
| K | 12 | 50 | 100 | 200 |
|---|---:|---:|---:|---:|
| C0 | 0,96 | 3,57 | 6,28 | 10,75 |
| C1, faixas A (16–24, 25–34, 35–44, 45–54, 55+) | 1,20 | 4,03 | 7,03 | 11,78 |
| C1, faixas B (16–21, 22–25, 26–30, 31–40, 41–50, 51+) | 1,19 | 4,03 | 6,99 | 11,72 |

- A C1 ganha da C0 nas **8 de 8 semanas**, em todo K. Os dois jogos de faixas empatam.
- **Prova (bootstrap por cliente, 200 réplicas, 42.956 clientes, 258.545 compras-alvo):**

| comparação | ganho | IC 95% | ganho relativo |
|---|---:|---|---:|
| C1 − C0, K = 12 | +0,23 pp | [+0,19; +0,27] | +24% sobre 0,95% |
| C1 − C0, K = 50 | +0,46 pp | [+0,40; +0,53] | +13% sobre 3,47% |

Os dois intervalos ficam longe do zero: o ganho se mantém com a correção de Holm para 2 comparações.

### C5 — mais vendidas nas seções do cliente (E6)
| seções compradas em N semanas | 12 por seção: cobertura % · candidatas | 50 por seção: cobertura % · candidatas |
|---|---|---|
| 4 | 1,47 · 18,3 | 4,36 · 76,0 |
| 12 | 2,82 · 38,7 | 8,24 · 160,3 |
| 26 | 3,95 · 60,3 | 11,39 · 249,8 |

Rendimento parecido com o da C0 do mesmo tamanho: C0 com 200 candidatas cobre 10,75%; C5 com 250 cobre 11,39%.

### C4 — "quem comprou X levou Y" (E7, versão leve)
| pares de | parceiros por peça | cobertura % | candidatas, média |
|---|---:|---:|---:|
| 4 semanas | 10 | 3,79 [3,00–5,04] | 24,7 |
| 4 semanas | 20 | 5,12 | 47,4 |
| 8 semanas | 10 | 3,80 | 24,8 |
| 8 semanas | 20 | 5,15 | 47,4 |

8 semanas de pares não acrescentam nada a 4. Com ~25 candidatas, a C4 cobre ~3,8%; a C0 com 50 cobre 3,6%.

## 4. As fontes juntas (E8)
Acrescentando uma fonte de cada vez (uma peça que já veio de uma fonte anterior não conta de novo):

| até a fonte | configuração | rodada 1 (C2 com 12 sem.): cobertura % · candidatas | rodada 2 (C2 com 26 sem.): cobertura % · candidatas | ganho por 10 candidatas (rodada 2) |
|---|---|---|---|---:|
| C2 | recompra | 2,63 · 7,3 | 3,03 · 13,1 | 2,3 pp |
| + C3 | outra cor, 12 semanas | 5,33 · 43,5 | 5,69 · 49,2 | 0,74 pp |
| + C4 | 10 parceiros, pares de 4 sem., peças do cliente de 4 sem. | 6,91 · 62,6 | 7,26 · 68,3 | 0,82 pp |
| + C1 | 50 da faixa (A) | 10,40 · 110,7 | 10,72 · 116,3 | 0,72 pp |
| + C5 | 12 por seção, seções de 12 sem. | 11,59 · 137,7 | 11,90 · 143,2 | 0,44 pp |

- Mínimo e máximo das 8 semanas, rodada 2 completa: 9,96% a 12,78%.
- A rodada 1 confere com a E2 e a E3 (2,63 e 5,33 idênticos).
- **Régua:** a C0 sozinha, entre os K medidos, cobre 6,28% com 100 candidatas e 10,75% com 200. A rodada 2 até a C1 cobre 10,72% com 116: com o mesmo número de candidatas, a C0 cobriria ~7,0% (interpolação linear entre K = 100 e 200, não medida).
- O ganho de cobertura por candidata **cai** a cada fonte: a C2 rende 2,3 pp a cada 10 candidatas; C3, C4 e C1 rendem 0,7 a 0,8 (o mesmo que as primeiras 100 da C0, 0,63 por 10); a C5 rende 0,44, perto da cauda da C0 (de 100 para 200: 0,45 por 10).

## 5. "Cesta" em moda (E9)
| canal | clientes-dia | peças distintas: p50 / p75 / p90 / p99 | média | % com 1 peça | valor × 59.000: p50 / p90 |
|---|---:|---|---:|---:|---|
| 1 | 36.133 | 2 / 3 / 5 / 11 | 2,69 | 34,2 | 2.497 / 6.796 |
| 2 | 47.236 | 2 / 4 / 7 / 17 | 3,49 | 27,3 | 3.949 / 12.794 |
| total | 83.369 | 2 / 4 / 6 / 15 | 3,14 | 30,3 | 3.097 / 10.188 |

Não há id de pedido; "cesta" só pode ser **cliente-dia-canal**. 70% das cestas têm 2 peças ou mais, então as métricas de cesta do Dunnhumby (peças por cesta, valor por cesta) fazem sentido com essa definição. A C4 já usa esse mesmo grão.

## 6. Para a Parada 3
**Opções de configuração das candidatas (para a fase 4):**
| opção | fontes | cobertura (semanas 6–13) | candidatas, média |
|---|---|---:|---:|
| **A (recomendada)** | C2 26 sem. · C3 12 sem. · C4 10 parceiros, pares de 4 sem. · C1 50 da faixa A | 10,72% | 116 |
| B | A + C5 (12 por seção, 12 sem.) | 11,90% | 143 |
| C | rodada 1 (C2 12 sem.) sem C5 | 10,40% | 111 |

**Por que A:** cada fonte de A rende pelo menos o que as primeiras 100 mais vendidas rendem. A C5 rende como a cauda da C0 e encarece o ordenador em 27 candidatas por cliente.

**Escolhas pendentes:** opção A, B ou C; e as faixas etárias da C1 (decisão nº 14), com A e B empatadas. A recomendação é o jogo A, mais simples.

**Escolhido:** opção A e faixas A (decisões nº 20 e 21).

## 7. E daí?
- **Conclusão:** histórico próprio e popularidade se complementam. A recompra é a fonte mais eficiente, mas cobre pouco; as mais vendidas da faixa etária fecham a lista. Com 116 candidatas, a lista cobre ~10,7% das compras da semana, contra ~7% da lista geral do mesmo tamanho.
- **Ação:** na fase 4, gerar as candidatas com a opção A sobre a base inteira, medir cobertura e MAP@12 nas semanas 0–5 (até aqui lacradas) e registrar tudo no MLflow.
- **Impacto esperado, com faixa:** cobertura entre 9% e 12% (pior e melhor semana de referência). Esse é o **teto** de acerto do ordenador: o MAP@12 será bem menor.
- **Limitações:** amostra de 10%; 8 semanas de verão (junho a agosto); cobertura não é MAP (a posição na lista só entra na fase 4); C4 em versão leve (pares só no mesmo dia).
