# hm-recomendacao

> **In English, briefly.** Two-stage fashion recommender on the H&M Kaggle dataset (31.8 million items sold to 1.36 million customers over two years), built on Databricks Free Edition with SQL, PySpark, LightGBM and MLflow. For each customer, a list of 12 items for the following week. The final list hits at least one purchased item for 12.7% of buyers in the last week, against 6.4% for the week's 12 best sellers, with bootstrap confidence intervals. Includes a retail dashboard (HTML + ECharts) and a one-page summary for a manager.

Projeto de portfólio com a base [H&M Personalized Fashion Recommendations](https://www.kaggle.com/competitions/h-and-m-personalized-fashion-recommendations) do Kaggle, feito no Databricks Free Edition.

**A pergunta:** para cada cliente, quais 12 peças ele vai comprar nos 7 dias seguintes ao fim da base (16 a 22/09/2020)? A métrica é a da competição, MAP@12. A versão de negócio é: quanto a mais acertamos com uma lista própria para cada cliente, em vez das 12 mais vendidas da semana para todo mundo?

**Painel:** https://caiosantosho2-dotcom.github.io/hm-recomendacao/ · **Resumo para o gestor:** [gestor.html](https://caiosantosho2-dotcom.github.io/hm-recomendacao/gestor.html)

## Resultado

Última semana da base, 68.984 clientes que compraram. O intervalo de 95% é de um bootstrap por cliente, com 200 réplicas e correção de Holm.

| lista | o que é | MAP@12 | clientes com pelo menos 1 peça certa |
|---|---|---:|---:|
| C0 | as 12 mais vendidas da semana anterior, iguais para todos | 0,0087 | 6,4% |
| O0a | regra: recompra → outra cor da mesma peça → "quem comprou X levou Y" → mais vendidas da faixa etária | 0,0257 | 9,6% |
| O1 | LightGBM LambdaRank reordenando as mesmas candidatas | 0,0304 | 12,7% |
| **O1h** | **lista final: O1 para quem comprou nos últimos 6 meses, O0a para cliente novo** | **0,0305** | **12,7%** |

- A lista final acerta pelo menos 1 peça para +6,2 pontos percentuais de clientes a mais que as 12 mais vendidas (IC 95%: 6,0 a 6,5). Nas quatro semanas de teste anteriores o ganho foi praticamente o mesmo (+6,4).
- O modelo ganhou da regra por 19% de MAP@12 na última semana e por 20% nas semanas 2 a 5. Os dois intervalos ficam inteiros acima de zero.
- Um resultado contrário ao esperado: com cliente novo, o modelo sozinho era **pior** que a regra (−15% nas semanas 2 a 5). Daí a lista híbrida. Ela foi escolhida na semana de validação, antes de olhar o teste.
- O teto é a cobertura das candidatas. Só 13,5% das peças compradas na última semana estavam entre as cerca de 116 candidatas por cliente, e o ordenador só reordena o que está ali.

Isso mede associação, não efeito causal. Para saber quanto a lista aumenta a venda, é preciso um piloto com grupo de controle (descrito na página do gestor).

## Como foi feito

```
CSV no Volume → bronze (texto, como veio) → silver (tipada, limpa, reconciliada) → gold
                                                                                  ├─ métricas do painel → JSON com contrato → site/
                                                                                  └─ rótulos → candidatas C0–C4 → O0a → variáveis → O1 (LightGBM) → O1h → avaliação + bootstrap → MLflow
```

1. **Perfil e limpeza.** O grão e as chaves foram provados com números. Cada regra de limpeza tem a contagem de linhas que afeta, e `bruto = limpo + rejeitado` fecha nas três tabelas, com 0 rejeitadas ([perfil](docs/perfil_hm.md), [limpeza](docs/limpeza_hm.md)).
2. **Exploração das fontes de candidatas** numa amostra de 10% dos clientes, em semanas separadas das de teste ([exploração](docs/exploracao_hm.md)).
3. **Candidatas e regra O0** na base inteira. Avaliação em 5 semanas de teste: a última da base e as semanas 2 a 5 antes dela. A semana 1 ficou só para escolhas ([candidatas](docs/candidatos_hm.md)).
4. **Modelo O1** com 29 variáveis, todas calculadas só com semanas anteriores à avaliada. Cada semana de teste tem um modelo treinado nas 3 semanas anteriores ([O1](docs/o1_hm.md)).
5. **Painel** com visão geral contra o ano anterior, sortimento, preço e remarcação, recomendação e metodologia ([painel](docs/painel_hm.md), [gold do painel](docs/painel_gold_hm.md)).

Cada escolha de método está em [docs/decisoes.md](docs/decisoes.md), com o motivo e o número que a sustentou. As métricas são definidas uma vez em [docs/metricas.md](docs/metricas.md).

### Como os números foram conferidos
- Cada tabela do painel foi refeita por outro caminho, direto da silver. A conferência dos JSONs contra a gold dá 0 diferenças.
- Para o vazamento, foi medida a menor distância entre qualquer variável e a semana avaliada: 1 semana.
- O MAP@12 foi calculado por dois caminhos, por janelas e por arrays (diferença máxima de 7e-17).
- O treino foi rodado duas vezes com a mesma semente, e os 43,6 milhões de scores saíram idênticos.
- O Job do pipeline foi rodado de novo da gold de recomendação em diante (16 min). As 10 tabelas regravadas saíram com hash idêntico ao de antes. A única mudança foram as listas O0 das semanas de treino 6–8, que passaram a existir e não entram em nenhuma avaliação.

## Plataforma

- **Databricks Free Edition:** Unity Catalog (catálogo `hm`, schemas `bronze`, `silver` e `gold`), Volume `hm.bronze.raw`, SQL warehouse 2X-Small e notebooks serverless.
- **SQL** para quase tudo. **PySpark + LightGBM 4.6.0** só no treino e na pontuação (`mapInPandas`).
- **MLflow:** experimentos `/Shared/hm-recomendacao/fase4_candidatos` e `/Shared/hm-recomendacao/fase6_o1`.
- **Job `hm-recomendacao pipeline`:** 26 tarefas, de bronze até o bootstrap e o registro no MLflow ([jobs/pipeline_hm.json](jobs/pipeline_hm.json)).
- **Painel:** HTML + ECharts, sem build, publicado pelo GitHub Pages a partir de `site/`.

## Como reproduzir

Pré-requisitos: conta no Databricks Free Edition, os 3 CSVs da competição no Volume `hm.bronze.raw` (catálogo e Volume criados por [sql/00_setup.sql](sql/00_setup.sql)) e o [Databricks CLI](https://docs.databricks.com/dev-tools/cli/) com login feito.

```powershell
# Ambiente local (só para criar o Job e exportar o painel)
python -m venv venv
.\venv\Scripts\pip install -r requirements.txt
$env:DATABRICKS_CONFIG_PROFILE = "<seu perfil do CLI>"

# Envia SQL e notebooks ao workspace, cria o Job e roda tudo (da gold de recomendação em diante levou 16 min)
.\venv\Scripts\python.exe scripts\criar_job.py --rodar

# Exporta os JSON do painel (valida contrato e só troca site/data se tudo passar) e confere contra a gold
.\venv\Scripts\python.exe scripts\exportar_painel.py
.\venv\Scripts\python.exe scripts\conferir_painel.py

# Painel local
.\venv\Scripts\python.exe -m http.server 8000 -d site
```

Os parâmetros ficam em `config/*.yaml`. A semente da amostra é `s1`, a do bootstrap é `b` e a do LightGBM é 42.

## Estrutura

| pasta | o que tem |
|---|---|
| `sql/` | um arquivo por etapa: `01_bronze`, `silver/`, `gold/metrics/` (painel), `gold/01…05` (candidatas e avaliação), `gold/o1/` (modelo), `gold/export/` (JSON do painel), `perfil/` e `exploracao/` |
| `notebooks/04_recomendacao/` | treino do O1, validação do híbrido e registro no MLflow |
| `jobs/` | definição do Job do pipeline |
| `scripts/` | criar o Job, exportar e conferir o painel, gerar contratos |
| `contracts/` | JSON Schema de cada arquivo do painel |
| `site/` | painel e página do gestor |
| `docs/` | spec, decisões, dicionário de métricas e o relatório de cada fase |
| `tests/` | testes da exportação |

## Limitações

- Mostra associação, não causa: o efeito da lista sobre a venda só se mede com grupo de controle.
- Os preços da base são uma escala anonimizada, então não há valor em dinheiro.
- O teto do acerto é a cobertura das candidatas (13,5%), e uma fonte nova (C5) ficou de fora por render pouco na exploração.
- O O1 foi treinado numa amostra de 10% dos clientes (limite de memória do serverless gratuito), com parâmetros escolhidos numa única semana de validação.
- Para cliente novo a lista ainda é uma regra simples.
- Os canais não são documentados na base. Pela ausência de venda durante o fechamento das lojas em 2020, o canal 1 é tratado como loja e o canal 2 como online.

Fora do escopo: imagens das peças, redes neurais e envio ao placar do Kaggle.
