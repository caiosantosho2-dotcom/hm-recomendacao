"""Confere os JSON do painel contra a gold por outro caminho (fase 5).

Lê cada tabela da gold crua (SELECT * sem os SQL de sql/gold/export/), aplica a mesma seleção de linhas em Python
e compara, linha a linha e coluna a coluna, com o JSON exportado: a diferença tem de ficar dentro de meia unidade
da casa arredondada. Também confere que nenhuma linha sobra ou falta.

Uso: $env:DATABRICKS_CONFIG_PROFILE = "<perfil>"; .\\venv\\Scripts\\python.exe scripts\\conferir_painel.py
"""
from __future__ import annotations

import json
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from exportar_painel import consultar  # noqa: E402  (só a função que roda SQL e converte tipos)

RAIZ = Path(__file__).resolve().parent.parent
DADOS = RAIZ / "site" / "data"

# arquivo: (tabela, filtro de linhas, {coluna do JSON: (coluna da gold, casas; None = igual exato)})
MAPA = {
    "kpis": ("hm.gold.kpi_periodo", lambda r: True, {
        "valor": ("valor_x59000", 0), "clientes": ("clientes", None), "cestas": ("cestas", None),
        "ticket": ("ticket_x59000", 1), "pecas_por_cliente": ("pecas_por_cliente", 3),
        "var_valor_aa": ("var_valor_aa", 4), "var_ticket_aa": ("var_ticket_aa", 4),
        "part_valor_canal": ("part_valor_canal", 4)}),
    "vendas_semana": ("hm.gold.vendas_semana", lambda r: True, {
        "valor": ("valor_x59000", 0), "pecas": ("pecas", None), "clientes": ("clientes", None),
        "valor_aa": ("valor_x59000_aa", 0), "var_valor_aa": ("var_valor_aa", 4)}),
    "mix": ("hm.gold.mix_departamento",
            lambda r: r["dimensao"] in ("grupo", "linha", "cor") or r["ranking_valor"] <= 20, {
        "posicao": ("ranking_valor", None), "valor": ("valor_x59000", 0), "part_valor": ("part_valor", 4),
        "part_valor_aa": ("part_valor_aa", 4), "dif_part_valor_aa": ("dif_part_valor_aa", 4)}),
    "preco_semana": ("hm.gold.preco_relativo",
                     lambda r: r["dimensao"] in ("total", "grupo") or (r["dimensao"] == "linha" and r["canal"] == "todos"), {
        "valor_abaixo": ("valor_x59000_abaixo", 0), "part_valor_abaixo": ("part_valor_abaixo", 4),
        "desconto_medio_abaixo": ("desconto_medio_abaixo", 4)}),
    "ciclo_vida": ("hm.gold.ciclo_vida_peca", lambda r: True, {
        "artigos_lancados": ("artigos_lancados", None), "part_valor_vida_acum": ("part_valor_vida_acum", 4),
        "part_pecas_abaixo": ("part_pecas_abaixo", 4)}),
    "clientes": ("hm.gold.clientes_novos_recompra", lambda r: True, {
        "clientes": ("clientes", None), "clientes_recompra": ("clientes_recompra", None),
        "taxa_recompra_8s": ("taxa_recompra_8s", 4)}),
    "recomendacao": ("hm.gold.avaliacao", lambda r: r["escopo"] == "base", {
        "clientes": ("clientes", None), "map12": ("map12", 5), "taxa_acerto": ("taxa_acerto", 4),
        "cobertura": ("cobertura_a", 4)}),
    "recomendacao_ic": ("hm.gold.avaliacao_ic", lambda r: True, {
        "diferenca": ("diferenca", 5), "ic_inf": ("ic_inf", 5), "ic_sup": ("ic_sup", 5),
        "ganho_relativo_pct": ("ganho_relativo_pct", 1)}),
}
# Grão de cada arquivo, com o nome da coluna na gold (para casar as linhas).
GRAO = {
    "kpis": ["periodo", "canal"], "vendas_semana": ["semana", "canal"],
    "mix": ["periodo", "canal", "dimensao", "item"], "preco_semana": ["semana", "canal", "dimensao", "item"],
    "ciclo_vida": ["semana_vida", "dimensao", "item"], "clientes": ["mes", "tipo_cliente"],
    "recomendacao": ["semana", "lista", "corte"], "recomendacao_ic": ["periodo", "comparacao", "metrica", "corte"],
}


def igual(json_v, gold_v, casas) -> bool:
    if json_v is None or gold_v is None:
        return json_v is None and gold_v is None
    if casas is None:
        return json_v == gold_v
    return abs(json_v - gold_v) <= 0.5 * 10 ** -casas + 1e-9


def main() -> int:
    from databricks.sdk import WorkspaceClient

    if not os.environ.get("DATABRICKS_CONFIG_PROFILE"):
        print("Defina DATABRICKS_CONFIG_PROFILE.", file=sys.stderr)
        return 1
    w = WorkspaceClient()
    wh = os.environ.get("HM_WAREHOUSE_ID") or next(iter(w.warehouses.list())).id
    total_dif = 0
    print(f"{'arquivo':<16} {'linhas gold':>11} {'linhas json':>11} {'valores':>8} {'diferentes':>10}")
    for nome, (tabela, filtro, colunas) in MAPA.items():
        gold = [r for r in consultar(w, wh, f"SELECT * FROM {tabela}") if filtro(r)]
        js = json.loads((DADOS / f"{nome}.json").read_text(encoding="utf-8"))
        chave = lambda r: tuple(str(r[c]) for c in GRAO[nome])  # noqa: E731
        por_chave = {chave(r): r for r in gold}
        dif = abs(len(gold) - len(js))
        valores = 0
        for linha in js:
            g = por_chave.get(chave(linha))
            if g is None:
                dif += 1
                continue
            for col_json, (col_gold, casas) in colunas.items():
                valores += 1
                if not igual(linha[col_json], g[col_gold], casas):
                    dif += 1
                    if dif <= 3:
                        print(f"   {nome} {chave(linha)} {col_json}: json {linha[col_json]} gold {g[col_gold]}")
        total_dif += dif
        print(f"{nome:<16} {len(gold):>11} {len(js):>11} {valores:>8} {dif:>10}")
    print(f"Diferenças sem explicação: {total_dif}")
    return 0 if total_dif == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
