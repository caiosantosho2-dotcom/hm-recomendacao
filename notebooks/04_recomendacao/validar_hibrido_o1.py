# Databricks notebook source
# MAGIC %md
# MAGIC # Fase 6 · Scores do O1 na semana 1 (validação), para a decisão do híbrido (nº 45)
# MAGIC Refaz o modelo do ajuste de `treinar_o1.py` com os parâmetros escolhidos (treino nas semanas 2–4, amostra s1,
# MAGIC 127 folhas, 200 por folha, 79 rodadas) e pontua a amostra da semana 1. Grava `hm.gold.scores_o1_validacao`.
# MAGIC Não toca em `hm.gold.scores_o1`. Conferência: o MAP@12 calculado aqui tem de repetir o 0,03138 do ajuste.
# MAGIC A comparação O1 × O0a × híbrido é feita em SQL (`sql/gold/o1/04_hibrido_validacao.sql`).

# COMMAND ----------

# MAGIC %pip install lightgbm==4.6.0 --quiet

# COMMAND ----------

dbutils.library.restartPython()

# COMMAND ----------

import lightgbm as lgb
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
PARAMS = {
    "objective": "lambdarank", "metric": "map", "eval_at": [12], "learning_rate": 0.05,
    "feature_fraction": 0.8, "bagging_fraction": 0.8, "bagging_freq": 1,
    "seed": SEMENTE, "deterministic": True, "force_row_wise": True, "num_threads": 4, "verbose": -1,
    "num_leaves": 127, "min_data_in_leaf": 200,
}
RODADAS = 79

# COMMAND ----------

def carregar(semanas):
    """Amostra s1 das semanas pedidas (igual a treinar_o1.py)."""
    feat = (spark.table("hm.gold.features_semana")
            .where(F.col("semana").isin(semanas) & F.col("na_amostra")))
    nrot = (spark.table("hm.gold.rotulos_semana").where(F.col("semana").isin(semanas))
            .groupBy("semana", "customer_id").agg(F.count("*").alias("n_rotulos")))
    df = feat.join(nrot, ["semana", "customer_id"], "left").toPandas()
    df = df.sort_values(["semana", "customer_id", "article_id"]).reset_index(drop=True)
    for c in CATEGORICAS:
        df[c] = df[c].astype("category")
    return df


def map12(df, score):
    d = df[["semana", "customer_id", "article_id", "comprou", "n_rotulos"]].copy()
    d["score"] = score
    d = d.sort_values(["semana", "customer_id", "score", "article_id"], ascending=[True, True, False, True])
    d["k"] = d.groupby(["semana", "customer_id"]).cumcount() + 1
    d = d[d["k"] <= 12]
    d["acertos"] = d.groupby(["semana", "customer_id"])["comprou"].cumsum()
    d["prec"] = np.where(d["comprou"] == 1, d["acertos"] / d["k"], 0.0)
    ap = d.groupby(["semana", "customer_id"]).agg(s=("prec", "sum"), n=("n_rotulos", "first"))
    return float((ap["s"] / np.minimum(ap["n"], 12)).mean())

# COMMAND ----------

treino = carregar([2, 3, 4])
grupos = treino.groupby(["semana", "customer_id"], sort=False).size().to_numpy()
modelo = lgb.train(PARAMS, lgb.Dataset(treino[FEATURES], label=treino["comprou"], group=grupos,
                                       categorical_feature=CATEGORICAS), num_boost_round=RODADAS)
del treino

valid = carregar([1])
score = modelo.predict(valid[FEATURES])
print({"linhas_semana1": len(valid), "map12_semana1_notebook": round(map12(valid, score), 6)})

saida = pd.DataFrame({"semana": valid["semana"].astype("int32"), "customer_id": valid["customer_id"],
                      "article_id": valid["article_id"], "score": score})
(spark.createDataFrame(saida, schema="semana INT, customer_id STRING, article_id STRING, score DOUBLE")
 .write.mode("overwrite").option("overwriteSchema", "true").saveAsTable("hm.gold.scores_o1_validacao"))
print(spark.table("hm.gold.scores_o1_validacao").count())
