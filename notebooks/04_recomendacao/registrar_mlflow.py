# Databricks notebook source
# MAGIC %md
# MAGIC # Fase 4 · registrar no MLflow os resultados das listas de recomendação
# MAGIC Lê `hm.gold.avaliacao` (escopo base, semanas 0 a 5) e `hm.gold.avaliacao_ic` e cria uma execução por lista.
# MAGIC Parâmetros iguais a `config/candidatos.yaml` (decisões nº 20, 21, 23 a 27). Não grava nenhuma tabela.

# COMMAND ----------

import mlflow

EXPERIMENTO = "/Shared/hm-recomendacao/fase4_candidatos"
PARAMETROS = {
    "c2_semanas": 26, "c3_semanas": 12, "c4_parceiros": 10, "c4_semanas_pares": 4,
    "c4_semanas_cliente": 4, "c1_k": 50, "faixas_idade": "16-24,25-34,35-44,45-54,55+",
    "tamanho_lista": 12, "novo_semanas": 26, "replicas_bootstrap": 200, "escopo": "base",
}
DESCRICAO = {
    "C0": "12 mais vendidas da semana anterior (régua)",
    "C1": "12 mais vendidas da faixa etária",
    "C2": "recompra, mais recente primeiro",
    "C3": "outra cor do mesmo modelo, por popularidade",
    "C4": "parceiros do mesmo cliente-dia",
    "O0a": "ordem escolhida: C2 > C3 > C4 > C1 (decisão nº 27)",
    "O0b": "variação: C2 > C1 > C3 > C4 (referência)",
}

avaliacao = spark.table("hm.gold.avaliacao").where("escopo = 'base'").toPandas()
intervalos = spark.table("hm.gold.avaliacao_ic").toPandas()
print(f"linhas de avaliação: {len(avaliacao)} · comparações com IC: {len(intervalos)}")

# COMMAND ----------

# No serverless o MLflow não pode ler spark.mlflow.modelRegistryUri: os endereços são definidos aqui.
mlflow.set_tracking_uri("databricks")
mlflow.set_registry_uri("databricks-uc")
mlflow.set_experiment(EXPERIMENTO)

for lista, descricao in DESCRICAO.items():
    dados = avaliacao[avaliacao["lista"] == lista]
    with mlflow.start_run(run_name=lista):
        mlflow.set_tags({"fase": "4", "lista": lista, "descricao": descricao})
        mlflow.log_params(PARAMETROS)
        for linha in dados.itertuples():
            sufixo = "" if linha.corte == "total" else "_" + linha.corte.replace(" ", "_")
            mlflow.log_metric("map12" + sufixo, float(linha.map12), step=int(linha.semana))
            mlflow.log_metric("taxa_acerto" + sufixo, float(linha.taxa_acerto), step=int(linha.semana))
            mlflow.log_metric("cobertura_a" + sufixo, float(linha.cobertura_a), step=int(linha.semana))
        semana0 = dados[(dados["semana"] == 0) & (dados["corte"] == "total")]
        if len(semana0) == 1:
            mlflow.log_metric("map12_teste_final", float(semana0["map12"].iloc[0]))
        if lista == "O0a":
            mlflow.log_table(intervalos, artifact_file="comparacoes_com_ic.json")

print("execuções registradas:", list(DESCRICAO))
