# Painel — hm-recomendacao (fase 5)

> Site estático em `site/` (HTML + ECharts 6.1), lendo só `site/data/*.json`, exportados da gold em 17/12/2026.
> Decisões nº 36 a 39. Definições das métricas: `docs/metricas.md`; números da gold: `docs/painel_gold_hm.md` e `docs/candidatos_hm.md`.

## Como atualizar e ver
```powershell
# 1. Exporta os JSON da gold (login do Databricks CLI; troca site/data só se tudo passar)
$env:DATABRICKS_CONFIG_PROFILE = "<perfil do CLI>"
.\venv\Scripts\python.exe scripts\exportar_painel.py
# 2. Confere cada número exportado contra a gold crua (tem de dar 0 diferenças)
.\venv\Scripts\python.exe scripts\conferir_painel.py
# 3. Abre o painel no navegador em http://localhost:8000
.\venv\Scripts\python.exe -m http.server 8000 -d site
```
Publicação: `.github/workflows/pages.yml` publica `site/` no GitHub Pages a cada push no `main` que mexa no site.

## O que cada aba responde
| aba | pergunta da spec | arquivos |
|---|---|---|
| Visão geral | 1 e 4: venda, clientes, ticket e peças contra o ano anterior; loja × online; novos e recompra | `kpis`, `vendas_semana`, `clientes` |
| Sortimento | 2: grupo, linha, departamento, tipo e cor que puxam a venda; ciclo de vida | `mix`, `ciclo_vida` |
| Preço e remarcação | 3: quanto vende abaixo do preço cheio, no tempo, por grupo e por linha | `preco_semana` |
| Recomendação | principal: lista própria × 12 mais vendidas, com IC; novo × recorrente; canal | `recomendacao`, `recomendacao_ic` |
| Metodologia | fonte, camadas, definições, o que ficou de fora, limitações | `manifest` |

Filtros de período (4/13/26/52 semanas) e canal valem nas abas 1 a 3; as abas 4 e 5 não têm filtro.

## Página para o gestor (fase 7)
`site/gestor.html` + `site/js/gestor.js`, com link no topo do painel (decisão nº 46). Em uma tela, mostra o que fazer, quanto vale e o que os números não dizem, com o desenho do piloto.
- "Quanto vale" usa a comparação O1h − C0 da taxa de acerto, com IC por bootstrap (`hm.gold.avaliacao_ic`, comparação acrescentada na fase 7). Ela aparece em clientes por 100 mil compradores, arredondada à centena.
- A única conta no navegador é a diferença em p.p. × 1.000, que só muda a escala.
- Na última semana: +6.200 clientes com peça certa a cada 100 mil, com cenário conservador de +6.000. Nas semanas 2 a 5: +6.400.

## Exportação
| arquivo | linhas | tamanho | fonte |
|---|---:|---:|---|
| periodos | 4 | 0,5 KB | `hm.gold.dim_periodo` |
| kpis | 12 | 5,6 KB | `hm.gold.kpi_periodo` |
| vendas_semana | 307 | 85 KB | `hm.gold.vendas_semana` |
| mix | 1.032 | 249 KB | `hm.gold.mix_departamento` (departamento e tipo: 20 maiores) |
| preco_semana | 4.025 | 762 KB | `hm.gold.preco_relativo` (linha só no canal "todos") |
| ciclo_vida | 156 | 41 KB | `hm.gold.ciclo_vida_peca` |
| clientes | 51 | 7 KB | `hm.gold.clientes_novos_recompra` |
| recomendacao | 252 | 29 KB | `hm.gold.avaliacao` (escopo base) |
| recomendacao_ic | 12 | 3 KB | `hm.gold.avaliacao_ic` |

O contrato barrou de verdade um erro na primeira rodada: a fase 4 grava taxa de acerto e cobertura em % (0–100), e o contrato esperava fração. A pasta antiga ficou intacta; o contrato foi corrigido para "percentual 0–100" (a exportação não pode dividir).

## Conferência e testes
| checagem | resultado |
|---|---|
| Cada número dos 8 arquivos de dados contra a gold crua (`scripts/conferir_painel.py`, sem os SQL de exportação) | 24.543 valores, **0 diferenças**; linhas iguais nos 8 arquivos |
| Ensaio de fumaça: as 4 abas desenhadas no Node com DOM e ECharts falsos, em todas as combinações de período, canal, recorte e IC | 480 casos, 0 erros, 0 séries vazias, 0 "undefined"/"NaN" |
| Testes da exportação (`tests/test_exportacao.py`) | 7/7: contrato falhando, coluna a mais, arquivo vazio e grão repetido mantêm a pasta antiga; sucesso troca a pasta e grava o manifest; nenhuma conta nos SQL de exportação; todo SQL tem contrato e grão |
| Teste dos 5 segundos em cada gráfico | **feito pelo Caio no navegador** (sem Playwright) |

## Limitações
- O ensaio de fumaça confere dados e código, não o visual: legibilidade, cores e celular ficam com a revisão no navegador.
- Os gráficos dependem do ECharts pelo CDN (jsDelivr).
- A página para o gestor fica para a fase 7.
