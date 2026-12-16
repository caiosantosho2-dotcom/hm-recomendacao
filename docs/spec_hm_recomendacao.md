# Spec do projeto H&M: recomendação e métricas de varejo

Versão 0.2, 15/12/2026 (recomendação em duas etapas, foco na geração de candidatos, fase de exploração). Documento vivo: cada decisão nova entra aqui antes de virar código.

## 1. Objetivo

Responder à pergunta original da competição da H&M no Kaggle e, a partir da mesma base, montar as métricas de varejo que já existem no painel do projeto Dunnhumby.

**Pergunta principal (como na competição):** para cada cliente, quais 12 peças ele vai comprar nos 7 dias seguintes ao fim da base?

**Versão de negócio da mesma pergunta:** quanto a mais acertaríamos se cada cliente recebesse uma lista própria de 12 peças, em vez das 12 mais vendidas da semana?

**Perguntas de apoio (painel):**
1. Como a venda, os clientes e o ticket evoluem, comparando com o mesmo período do ano anterior?
2. Quais departamentos, tipos de peça e cores puxam a venda, online e na loja?
3. Quanto da venda acontece com preço abaixo do preço cheio da peça, e como é o ciclo de vida de uma peça?
4. Quem são os clientes novos e quantos voltam a comprar?

## 2. Dados

Fonte: competição "H&M Personalized Fashion Recommendations" no Kaggle (exige conta no Kaggle e aceitar as regras da competição).

| Arquivo | Conteúdo | Tamanho aproximado |
|---|---|---|
| transactions_train.csv | data, cliente, peça, preço, canal | 31,8 milhões de linhas, set/2018 a set/2020 |
| customers.csv | idade, status no clube, frequência de newsletter, CEP com hash | 1,37 milhão de clientes |
| articles.csv | hierarquia (grupo, departamento, tipo), cor, estampa, descrição | 105 mil peças |
| images/ | fotos das peças | **fora do escopo** |

Regras:
- Licença para uso não comercial e pesquisa. Nenhum dado bruto vai para o GitHub; o repositório leva só código, spec e resultados agregados.
- O preço vem numa escala transformada, não em moeda. **A confirmar na exploração.** Se confirmado, todas as análises de preço usam valores relativos (preço da transação dividido pelo maior preço da peça).

## 3. Plataforma

Databricks Free Edition.

- Catálogo `hm` no Unity Catalog, com os schemas `bronze`, `silver` e `gold`.
- Arquivos brutos num Volume (`hm.bronze.raw`), carregados uma vez.
- Notebooks em PySpark e SQL, versionados no GitHub pela integração Git do Databricks.
- MLflow para registrar cada regra e cada modelo, com parâmetros e métricas.
- Jobs para rodar a sequência bronze, silver, gold e avaliação.

Limites a respeitar: só compute serverless, um SQL warehouse 2X-Small, cotas que se renovam. Trabalhar com amostras na exploração e rodar a base inteira só nas etapas finais.

## 4. Camadas

**Bronze:** os três CSVs como vieram, em Delta, com data de carga e nome do arquivo de origem. Nada é corrigido.

**Silver:**
- `transacoes`: tipos corretos, data como data, canal com nome (online, loja), semana numerada.
- `clientes`: idade com faixa etária; idade faltante fica marcada, não preenchida.
- `pecas`: hierarquia com nomes de negócio.
- Linhas rejeitadas ficam numa tabela própria, com o motivo, como no projeto Dunnhumby.

**Gold:**
- Métricas do painel: `vendas_semana`, `mix_departamento`, `preco_relativo`, `ciclo_vida_peca`, `clientes_novos_recompra`.
- Recomendação: `candidatos_semana` (peças candidatas por cliente e por regra), `rotulos_semana` (o que o cliente comprou de fato), `avaliacao` (resultado de cada regra e modelo por semana).
- Cada métrica tem uma definição só, usada pelo painel e pelas análises.

## 5. Avaliação da recomendação

**Divisão no tempo, nunca aleatória:**
- Teste final: a última semana da base (16 a 22/09/2020).
- Validação: a semana anterior.
- Teste no passado: as 4 semanas antes do teste, para ver se o resultado se mantém e calcular a margem de erro.
- Só entra na construção da lista o que aconteceu antes da semana avaliada.

**Métricas:**
- MAP@12, a métrica da competição: as peças compradas aparecem entre as 12 recomendadas, e em que posição.
- Taxa de acerto: % de clientes com pelo menos 1 peça certa entre as 12.
- Cobertura das candidatas: % das compras reais que estavam entre as candidatas (ver seção 6).
- Resultados separados para cliente novo e recorrente, e por canal.
- Intervalo de confiança por bootstrap por cliente (skill margem-de-erro).

## 6. Recomendação em duas etapas: candidatos e ordenação

É o formato usado pela maioria das equipes do topo da competição. A lição do 1º lugar: a forma de gerar candidatos pesou mais do que criar muitas variáveis. Por isso o foco do projeto está na etapa 1.

### Etapa 1: gerar candidatos (o foco)

Para cada cliente, juntar algumas dezenas de peças candidatas, vindas de várias fontes. Cada fonte é medida sozinha e depois em conjunto.

| Fonte | O que traz | Por que existe |
|---|---|---|
| C0 | As mais vendidas da última semana, iguais para todos | Piso mínimo; resolve cliente sem histórico |
| C1 | As mais vendidas da última semana na faixa etária do cliente | Personalização mais simples possível |
| C2 | Peças que o próprio cliente comprou nas últimas semanas | Na moda, o cliente recompra e troca tamanho |
| C3 | Variações da mesma peça (mesmo código de produto, outra cor) das compras recentes do cliente | Quem gostou de uma peça costuma levar outra cor |
| C4 | "Quem comprou X levou Y" a partir das compras recentes do cliente | Lógica de cesta já usada no projeto Dunnhumby |
| C5 | As mais vendidas recentes nas seções em que o cliente já comprou | Personaliza a popularidade pelo gosto do cliente |

Duas medidas guiam essa etapa:
- **Cobertura:** que % das compras reais da semana avaliada aparece entre as candidatas. Se a peça não está entre as candidatas, nenhum modelo consegue recomendar.
- **MAP@12 de cada fonte sozinha**, pegando as 12 primeiras dela.

### Etapa 2: ordenar as candidatas

| Etapa | O que é | Quando entra |
|---|---|---|
| O0 | Ordem por regra simples (ex.: recompra primeiro, depois popularidade) | Logo após a etapa 1 |
| O1 | LightGBM com objetivo de ranking (LambdaRank), treinado na semana anterior à avaliada | Só depois de O0 medido |
| O2 | Combinação com CatBoost | Opcional, só se O1 estiver estável |

Cada passo só vale se ganhar do anterior com margem de erro.

## 7. Painel

Mesmo estilo do painel anterior (HTML e ECharts, publicado no GitHub Pages), alimentado por JSONs exportados da gold.

Abas:
1. **Visão geral:** venda, clientes, ticket e peças por cliente, contra o ano anterior; online contra loja.
2. **Sortimento:** departamentos, tipos de peça e cores que puxam venda; ciclo de vida da peça.
3. **Preço e remarcação:** % da venda abaixo do preço cheio, por departamento e ao longo do tempo.
4. **Recomendação:** resultado de cada regra e do modelo, com margem de erro; cliente novo e recorrente.
5. **Metodologia:** fonte, camadas, regras, o que ficou de fora e por quê.

Mais uma página de recomendação para o gestor: o que fazer e quanto isso vale.

## 8. Cuidados conhecidos

- Vazamento de informação: nenhuma feature pode usar dado da semana avaliada.
- Muitos clientes compraram uma vez só; para eles a fonte é a C0 ou a C1.
- Idade e newsletter têm valores faltando; faltante não é aleatório.
- Peça nova sem histórico não aparece nas regras de recompra.
- Comparação contra o ano anterior só existe no segundo ano da base.

## 9. Fases

| Fase | Entrega | Pronto quando |
|---|---|---|
| 0. Preparação | Conta no Kaggle e no Databricks, download, Volume criado | Os três CSVs estão no Volume |
| 0.5 Exploração | Perfil da base com a skill perfil (integridade na base inteira, distribuições numa amostra com tamanho decidido por teste de estabilidade); faltantes da idade; escala do preço | Relatório de exploração com as decisões que ele gerou |
| 1. Bronze | Três tabelas Delta | Contagem de linhas bate com os CSVs |
| 2. Silver | Tabelas limpas e tabela de rejeitadas | Totais de venda batem com a bronze, diferenças explicadas |
| 3. Gold do painel | Métricas do painel | Cada métrica conferida por outro caminho |
| 4. Candidatos C0 a C5 e ordem O0 | Cobertura e MAP@12 de cada fonte e do conjunto | Tabela de resultados com margem de erro no MLflow |
| 5. Painel | Abas 1 a 5 publicadas | Teste dos 5 segundos em cada gráfico |
| 6. Ordenador O1 | LightGBM LambdaRank sobre as candidatas | Ganha do O0 com margem de erro, ou o resultado negativo é documentado |
| 7. Fechamento | README, página para o gestor, post | Revisado sem jeito de IA |

## 10. Fora do escopo nesta versão

Imagens das peças, redes neurais, chat com os dados e envio para o placar do Kaggle.

## 11. Decisões em aberto

- Confirmar a escala do preço.
- Definir quantas semanas de histórico entram nas fontes C2 a C5 e quantas candidatas por cliente.
- Escolher quais métricas do painel Dunnhumby fazem sentido em moda (cesta, por exemplo, muda de sentido quando o pedido online tem várias peças).
