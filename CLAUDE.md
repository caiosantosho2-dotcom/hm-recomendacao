# hm-recomendacao — regras do projeto

## Objetivo
Projeto de portfólio sobre a base H&M Personalized Fashion Recommendations (Kaggle), no **Databricks Free Edition**. Detalhes em [docs/spec_hm_recomendacao.md](docs/spec_hm_recomendacao.md) (v0.2).

- **Pergunta principal:** para cada cliente, quais 12 peças ele vai comprar nos 7 dias seguintes ao fim da base (MAP@12, como na competição).
- **Versão de negócio:** quanto a mais acertamos com uma lista própria de 12 peças por cliente, em vez das 12 mais vendidas da semana.
- **Como:** recomendação em duas etapas. Foco na **geração de candidatos** (fontes C0–C5: populares, populares por faixa etária, recompra, outra cor da mesma peça, "quem comprou X levou Y", populares nas seções do cliente). Depois vem a ordenação: O0 por regra simples, O1 LightGBM LambdaRank só depois do O0 medido, e O2 CatBoost, que é opcional.
- **Avaliação:** divisão no tempo, nunca aleatória. Teste = última semana (16–22/09/2020), validação = semana anterior, mais 4 semanas de teste no passado. Métricas: MAP@12, taxa de acerto, cobertura das candidatas, com IC por bootstrap por cliente e separação novo/recorrente e canal. Sem vazamento: nada da semana avaliada entra na lista.
- **Painel de varejo** (estilo do projeto Dunnhumby, HTML + ECharts, GitHub Pages): visão geral contra o ano anterior, sortimento, preço e remarcação, recomendação e metodologia, mais uma página para o gestor.
- **Plataforma:** catálogo `hm` (bronze/silver/gold), Volume `hm.bronze.raw`, PySpark/SQL, MLflow para cada regra e modelo, Jobs. Só serverless e warehouse 2X-Small: amostra na exploração, base inteira só no fim.
- **Fora do escopo:** imagens, redes neurais, chat com os dados, envio ao Kaggle.

## Estado atual
- Fase 0 (setup) e Fase 1 (bronze) feitas no navegador do Databricks:
  - catálogo `hm`;
  - Volume `hm.bronze.raw` com os 3 CSVs (articles, customers, transactions);
  - tabelas Delta `hm.bronze.articles`, `hm.bronze.customers`, `hm.bronze.transactions`, **todas as colunas como texto**.
- Fase 0.5 (exploração): perfil das 3 tabelas feito (`sql/perfil/*.sql` rodados pelo MCP, resultado em `docs/perfil_hm.md`). Amostra de 10% dos clientes, semente `s1` (decisão nº 10); preço relativo confirmado (decisão nº 3). Regras aprovadas (decisão nº 11).
- Fase de limpeza (silver) rodada: `hm.silver.articles`, `customers`, `transactions` (+ `*_rejected`, vazias) a partir de `sql/silver/*.sql`; relatório em `docs/limpeza_hm.md`. Commit `e0c0a46`.
- Exploração das fontes de candidatas (semanas 6–13, amostra 10%): `sql/exploracao/e1…e9`, relatório `docs/exploracao_hm.md`, dicionário `docs/metricas.md`. Concluída: opção A e faixas A (decisões nº 20 a 22).
- Fase 4 (candidatas e O0) feita na base inteira: `sql/gold/01…06`, tabelas `hm.gold.rotulos_semana`, `candidatos_semana`, `listas_semana`, `ap_cliente`, `avaliacao`, `avaliacao_ic`; MLflow `/Shared/hm-recomendacao/fase4_candidatos`; relatório `docs/candidatos_hm.md`. Semana 0: MAP@12 O0a 0,0257 contra C0 0,0087.
- Fase 3 (gold do painel) feita: `sql/gold/metrics/00…08` (funções `hm.gold.razao`/`variacao` + 8 tabelas), conferência `90_conferencia.sql` (9/9), parâmetros `config/painel.yaml`, relatório `docs/painel_gold_hm.md`, decisões nº 28 a 35. 
- Fase 5 (painel) feita: `site/` (5 abas, ECharts), exportação `scripts/exportar_painel.py` + `sql/gold/export/` + `contracts/`, conferência `scripts/conferir_painel.py` (0 diferenças), testes `tests/`, publicação `.github/workflows/pages.yml`; relatório `docs/painel_hm.md`, decisões nº 36 a 39. 
- Fase 6 (O1 LightGBM) feita: `sql/gold/o1/01…04`, `notebooks/04_recomendacao/treinar_o1.py` e `registrar_o1.py` e `validar_hibrido_o1.py` (Jobs serverless), `config/o1.yaml`, tabelas `hm.gold.features_semana`, `scores_o1`, `scores_o1_validacao`, `listas_o1` (O1 e O1h); O1 avaliado pela conta da fase 4. Semana 0: MAP@12 O1 0,0304 contra O0a 0,0257 (+18%, IC acima de zero); pior para clientes novos, então a lista final é a **O1h** (O1 para recorrentes, O0a para novos; escolhida na semana 1, decisão nº 45): 0,0305 na semana 0, +20% sobre a O0a nas semanas 2–5. Relatório `docs/o1_hm.md`, decisões nº 40 a 45.
- Fase 7 (fechamento) feita: `README.md` (com resumo em inglês), página do gestor `site/gestor.html` + `site/js/gestor.js` (lê O1h − C0 de `avaliacao_ic`), Job `hm-recomendacao pipeline` (`jobs/pipeline_hm.json`, criado por `scripts/criar_job.py`, 26 tarefas), rascunho do post `docs/post_linkedin.md`; decisões nº 46 a 50. Falta do Caio: revisar textos, `git push` e Pages.
- MCP `system-ai-dbsql` ligado ao Claude Code (decisão nº 8): o Claude pode rodar SQL no warehouse do Databricks.
- Skills perfil, limpeza, lakehouse, metricas, analise e validar ganharam o modo Databricks (decisão nº 5). Ao usá-las aqui, ler o `referencias/modo_databricks.md` de cada uma.
- Decisões em aberto da spec (seção 11) fechadas: janelas e candidatas (nº 20), cesta = cliente-dia-canal (nº 22). Métricas do painel escolhidas na fase 3 (nº 28 a 35).

## Estrutura
- `docs/` — spec e `decisoes.md` (toda decisão tomada vai lá).
- `sql/` — scripts SQL das fases (00_setup, 01_bronze, 02_exploracao_integridade, ...).
- `notebooks/00_exploracao` … `notebooks/04_recomendacao` — notebooks de cada fase.

## Regras
- Nunca ler, imprimir ou copiar tokens, `.env`, `kaggle.json` ou credenciais.
- Nunca versionar dados (csv, zip, parquet) nem segredos.
- Nunca fazer `git push` sem o Caio pedir.
- Testes só no final de cada fase.
- Não usar Playwright.
- Toda decisão estatística ou de modelagem: apresentar opções e riscos e **esperar a escolha do Caio**. Decisão tomada vai para `docs/decisoes.md`.
- **MCP dbsql (Databricks):** só `SELECT`, `DESCRIBE` e `SHOW`, e só SQL que está em arquivo do repositório (ex.: `sql/perfil/`). Qualquer escrita (`CREATE`, `INSERT`, `ALTER`, `DROP`...) exige mostrar o SQL ao Caio e esperar um "sim" por comando. Resultados só agregados: nunca trazer linhas individuais de cliente para a conversa.
