# Databricks notebook source
# MAGIC %md
# MAGIC # Fase 6 · Registro do resultado oficial do O1 no MLflow
# MAGIC Lê `hm.gold.avaliacao` (escopo base) e `hm.gold.avaliacao_ic`, depois que o SQL da fase 4 avaliou a lista O1.
# MAGIC Uma execução "O1 avaliação" no experimento `/Shared/hm-recomendacao/fase6_o1`, com o MAP@12 e o acerto
# MAGIC de O1 e O0a por semana de teste e a tabela de IC da comparação O1 − O0a.

# COMMAND ----------

import mlflow

mlflow.set_tracking_uri("databricks")
mlflow.set_registry_uri("databricks-uc")
mlflow.set_experiment("/Shared/hm-recomendacao/fase6_o1")

aval = (spark.table("hm.gold.avaliacao")
        .where("escopo = 'base' AND corte = 'total' AND lista IN ('O1', 'O0a', 'C0') AND semana IN (0, 2, 3, 4, 5)")
        .orderBy("semana").toPandas())
ic = spark.table("hm.gold.avaliacao_ic").where("comparacao = 'O1 − O0a'").toPandas()

with mlflow.start_run(run_name="O1 avaliação (MAP@12 oficial, base inteira)"):
    mlflow.log_params({"semanas_teste": "0,2,3,4,5", "fonte": "hm.gold.avaliacao escopo base",
                       "regua": "O0a", "bootstrap": "200 réplicas por cliente, Holm"})
    for _, r in aval.iterrows():
        mlflow.log_metric(f"map12_{r['lista']}", float(r["map12"]), step=int(r["semana"]))
        mlflow.log_metric(f"taxa_acerto_{r['lista']}", float(r["taxa_acerto"]), step=int(r["semana"]))
    s0 = aval[aval["semana"] == 0].set_index("lista")
    mlflow.log_metric("map12_teste_final_O1", float(s0.loc["O1", "map12"]))
    mlflow.log_metric("map12_teste_final_O0a", float(s0.loc["O0a", "map12"]))
    mlflow.log_table(ic, "ic_O1_menos_O0a.json")
print(aval[["semana", "lista", "map12", "taxa_acerto"]])
print(ic[["periodo", "metrica", "corte", "diferenca", "ic_inf", "ic_sup", "p_holm"]])
