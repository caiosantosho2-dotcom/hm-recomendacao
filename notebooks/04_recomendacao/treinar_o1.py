# Databricks notebook source
# MAGIC %md
# MAGIC # Fase 6 · Ordenador O1 (LightGBM LambdaRank)
# MAGIC Reordena as candidatas da fase 4 com um modelo de ranking (decisões nº 40 a 44).
# MAGIC 1. **Ajuste:** grade de 6 combinações; treino nas semanas 2–4, validação na semana 1, amostra s1 de 10%.
# MAGIC 2. **Teste:** para cada semana w em (0, 2, 3, 4, 5), treina nas semanas w+1 a w+3 (amostra) com os parâmetros
# MAGIC    escolhidos e pontua a base inteira da semana w. Grava `hm.gold.scores_o1`.
# MAGIC 3. **MLflow:** experimento `/Shared/hm-recomendacao/fase6_o1`, uma execução de ajuste e uma por semana de teste.
# MAGIC
# MAGIC Regra de vazamento: as variáveis de `hm.gold.features_semana` usam só semanas anteriores à avaliada.
# MAGIC O MAP@12 oficial do O1 sai do SQL da fase 4 (`sql/gold/04_avaliacao.sql`), não deste notebook.

# COMMAND ----------

# MAGIC %pip install lightgbm==4.6.0 --quiet

# COMMAND ----------

dbutils.library.restartPython()

# COMMAND ----------

import json

import lightgbm as lgb
import mlflow
import numpy as np
import pandas as pd
from pyspark.sql import functions as F

SEMENTE = 42
FEATURES = [
    "pos_c0", "pos_c1", "pos_c2", "pos_c3", "pos_c4", "n_fontes",
    "cli_peca_4s", "cli_peca_12s", "cli_peca_26s", "cli_peca_semanas_desde", "cli_modelo_26s",
    "cli_dias_26s", "cli_pecas_26s", "cli_semanas_desde", "cli_part_online",
    "cli_part_grupo_da_peca", "cli_part_linha_da_peca", "cli_idade",
    "peca_vendas_1s", "peca_vendas_4s", "peca_vendas_26s", "peca_clientes_1s", "peca_tendencia",
    "peca_preco_rel_max", "peca_idade_dias",
    "index_group_no", "garment_group_no", "product_type_no", "perceived_colour_master_id",
]
CATEGORICAS = ["index_group_no", "garment_group_no", "product_type_no", "perceived_colour_master_id"]
BASE_PARAMS = {
    "objective": "lambdarank", "metric": "map", "eval_at": [12], "learning_rate": 0.05,
    "feature_fraction": 0.8, "bagging_fraction": 0.8, "bagging_freq": 1,
    "seed": SEMENTE, "deterministic": True, "force_row_wise": True, "num_threads": 4, "verbose": -1,
}
GRADE = [{"num_leaves": nl, "min_data_in_leaf": md} for nl in (31, 63, 127) for md in (50, 200)]
SEMANAS_TESTE = [0, 2, 3, 4, 5]
SEMANAS_TREINO = 3
MAX_RODADAS = 1000
PARADA = 50

mlflow.set_tracking_uri("databricks")
mlflow.set_registry_uri("databricks-uc")
mlflow.set_experiment("/Shared/hm-recomendacao/fase6_o1")

# COMMAND ----------

def carregar(semanas):
    """Amostra s1 das semanas pedidas, ordenada por grupo (semana, cliente), com o nº de peças compradas."""
    feat = (spark.table("hm.gold.features_semana")
            .where(F.col("semana").isin(semanas) & F.col("na_amostra")))
    nrot = (spark.table("hm.gold.rotulos_semana").where(F.col("semana").isin(semanas))
            .groupBy("semana", "customer_id").agg(F.count("*").alias("n_rotulos")))
    df = feat.join(nrot, ["semana", "customer_id"], "left").toPandas()
    df = df.sort_values(["semana", "customer_id", "article_id"]).reset_index(drop=True)
    for c in CATEGORICAS:
        df[c] = df[c].astype("category")
    return df


def grupos(df):
    return df.groupby(["semana", "customer_id"], sort=False).size().to_numpy()


def map12(df, score):
    """MAP@12 como na competição: AP sobre as 12 primeiras, dividido por min(peças compradas, 12)."""
    d = df[["semana", "customer_id", "article_id", "comprou", "n_rotulos"]].copy()
    d["score"] = score
    d = d.sort_values(["semana", "customer_id", "score", "article_id"], ascending=[True, True, False, True])
    d["k"] = d.groupby(["semana", "customer_id"]).cumcount() + 1
    d = d[d["k"] <= 12]
    d["acertos"] = d.groupby(["semana", "customer_id"])["comprou"].cumsum()
    d["prec"] = np.where(d["comprou"] == 1, d["acertos"] / d["k"], 0.0)
    ap = d.groupby(["semana", "customer_id"]).agg(s=("prec", "sum"), n=("n_rotulos", "first"))
    return float((ap["s"] / np.minimum(ap["n"], 12)).mean())


def dataset(df):
    return lgb.Dataset(df[FEATURES], label=df["comprou"], group=grupos(df), categorical_feature=CATEGORICAS,
                       free_raw_data=False)

# COMMAND ----------

# MAGIC %md ## 1. Ajuste: treino nas semanas 2–4, validação na semana 1 (amostra)

# COMMAND ----------

treino_aj = carregar([2, 3, 4])
valid_aj = carregar([1])
d_treino, d_valid = dataset(treino_aj), dataset(valid_aj)
resultados = []
with mlflow.start_run(run_name="O1 ajuste (treino 2-4, validação 1)"):
    mlflow.log_params({"semanas_treino": "2,3,4", "semana_validacao": 1, "amostra": "s1 10%",
                       "linhas_treino": len(treino_aj), "linhas_validacao": len(valid_aj)})
    for i, extra in enumerate(GRADE):
        params = {**BASE_PARAMS, **extra}
        modelo = lgb.train(params, d_treino, num_boost_round=MAX_RODADAS, valid_sets=[d_valid],
                           callbacks=[lgb.early_stopping(PARADA, verbose=False)])
        m = map12(valid_aj, modelo.predict(valid_aj[FEATURES], num_iteration=modelo.best_iteration))
        resultados.append({**extra, "melhor_rodada": modelo.best_iteration, "map12_validacao": m})
        mlflow.log_metric("map12_validacao", m, step=i)
        print(extra, modelo.best_iteration, round(m, 5))
    escolhido = max(resultados, key=lambda r: (r["map12_validacao"], -r["num_leaves"]))
    mlflow.log_dict({"grade": resultados, "escolhido": escolhido}, "ajuste.json")
    mlflow.log_metric("map12_validacao_escolhido", escolhido["map12_validacao"])
print("escolhido:", escolhido)
del d_treino, d_valid, treino_aj, valid_aj

# COMMAND ----------

# MAGIC %md ## 2. Um modelo por semana de teste; pontua a base inteira da semana

# COMMAND ----------

PARAMS_FINAIS = {**BASE_PARAMS, "num_leaves": escolhido["num_leaves"], "min_data_in_leaf": escolhido["min_data_in_leaf"]}
RODADAS = escolhido["melhor_rodada"]
schema_score = "semana INT, customer_id STRING, article_id STRING, score DOUBLE"
pontuados = []
resumo = []
for w in SEMANAS_TESTE:
    semanas = list(range(w + 1, w + 1 + SEMANAS_TREINO))
    treino = carregar(semanas)
    modelo = lgb.train(PARAMS_FINAIS, dataset(treino), num_boost_round=RODADAS)
    texto_modelo = modelo.model_to_string()
    importancia = dict(zip(FEATURES, modelo.feature_importance("gain").round(1).tolist()))

    def pontuar(lotes, texto=texto_modelo):
        m = lgb.Booster(model_str=texto)
        for pdf in lotes:
            x = pdf[FEATURES].copy()
            for c in CATEGORICAS:
                x[c] = x[c].astype("category")
            yield pd.DataFrame({"semana": pdf["semana"].astype("int32"), "customer_id": pdf["customer_id"],
                                "article_id": pdf["article_id"], "score": m.predict(x)})

    base_w = spark.table("hm.gold.features_semana").where(F.col("semana") == w).select("semana", "customer_id", "article_id", *FEATURES)
    pontuados.append(base_w.mapInPandas(pontuar, schema=schema_score))
    with mlflow.start_run(run_name=f"O1 semana {w} (treino {semanas[0]}-{semanas[-1]})"):
        mlflow.log_params({**{k: v for k, v in PARAMS_FINAIS.items() if k != "eval_at"}, "rodadas": RODADAS,
                           "semana_teste": w, "semanas_treino": ",".join(map(str, semanas)), "linhas_treino": len(treino)})
        mlflow.log_dict(importancia, "importancia_gain.json")
        mlflow.log_text(texto_modelo, "modelo_lightgbm.txt")
    resumo.append({"semana": w, "linhas_treino": len(treino), "positivos": int(treino["comprou"].sum())})
    del treino

scores = pontuados[0]
for p in pontuados[1:]:
    scores = scores.unionByName(p)
scores.write.mode("overwrite").option("overwriteSchema", "true").saveAsTable("hm.gold.scores_o1")
print(resumo)
print(spark.table("hm.gold.scores_o1").groupBy("semana").count().orderBy("semana").collect())
