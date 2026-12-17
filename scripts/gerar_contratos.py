"""Gera contracts/<arquivo>.schema.json a partir da especificação abaixo (fase 5, decisão nº 36).

Rodar só quando o formato de um JSON do painel mudar:  .\\venv\\Scripts\\python.exe scripts\\gerar_contratos.py
Os contratos gerados são versionados; o exportador (scripts/exportar_painel.py) valida contra eles.
Tipos: i = inteiro, n = número, s = texto, f = fração 0–1, p = percentual 0–100,
v = variação (número, pode ser negativo).
Sufixo '?' = pode ser nulo.
"""
import json
from pathlib import Path

VERSAO = "1.0.0"
CANAIS = ["todos", "canal 1", "canal 2"]

ESPEC = {
    "periodos": {"periodo": "s", "semanas": "i", "data_ini": "s", "data_fim": "s",
                 "data_ini_aa": "s", "data_fim_aa": "s"},
    "kpis": {"periodo": "s", "canal": "canal", "valor": "i", "pecas": "i", "clientes": "i", "cestas": "i",
             "ticket": "n", "pecas_por_cesta": "n", "pecas_por_cliente": "n", "cestas_por_cliente": "n",
             "valor_aa": "i?", "pecas_aa": "i?", "clientes_aa": "i?", "cestas_aa": "i?",
             "ticket_aa": "n?", "pecas_por_cliente_aa": "n?",
             "var_valor_aa": "v?", "var_pecas_aa": "v?", "var_clientes_aa": "v?", "var_cestas_aa": "v?",
             "var_ticket_aa": "v?", "part_valor_canal": "f"},
    "vendas_semana": {"semana": "i", "data_ini": "s", "data_fim": "s", "canal": "canal",
                      "valor": "i", "pecas": "i", "clientes": "i", "cestas": "i",
                      "ticket": "n", "pecas_por_cesta": "n",
                      "valor_aa": "i?", "pecas_aa": "i?", "clientes_aa": "i?",
                      "var_valor_aa": "v?", "var_clientes_aa": "v?"},
    "mix": {"periodo": "s", "canal": "canal", "dimensao": "s", "item": "s", "posicao": "i",
            "valor": "i", "pecas": "i", "artigos_vendidos": "i",
            "part_valor": "f", "part_valor_aa": "f?", "var_valor_aa": "v?", "dif_part_valor_aa": "v?"},
    "preco_semana": {"semana": "i", "canal": "canal", "dimensao": "s",
                     "item": "s", "valor": "i", "valor_abaixo": "i",
                     "part_valor_abaixo": "f", "part_pecas_abaixo": "f", "desconto_medio_abaixo": "f?"},
    "ciclo_vida": {"semana_vida": "i", "dimensao": "s", "item": "s", "artigos_lancados": "i",
                   "artigos_com_venda": "i", "valor": "i", "pecas": "i", "pecas_abaixo": "i",
                   "part_artigos_com_venda": "f", "part_valor_vida": "f", "part_valor_vida_acum": "f",
                   "part_pecas_abaixo": "f"},
    "clientes": {"mes": "s", "tipo_cliente": "s", "clientes": "i", "clientes_recompra": "i?",
                 "part_clientes": "f", "taxa_recompra_8s": "f?"},
    "recomendacao": {"semana": "i", "lista": "s", "corte": "s", "clientes": "i",
                     "map12": "f", "taxa_acerto": "p", "cobertura": "p"},
    "recomendacao_ic": {"periodo": "s", "comparacao": "s", "metrica": "s", "corte": "s",
                        "clientes": "i", "clientes_semana": "i", "diferenca": "v", "ic_inf": "v", "ic_sup": "v",
                        "ganho_relativo_pct": "v?", "p_boot": "f", "p_holm": "f"},
}


def coluna(tipo: str) -> dict:
    nulo = tipo.endswith("?")
    tipo = tipo.rstrip("?")
    if tipo == "canal":
        s = {"type": "string", "enum": CANAIS}
    elif tipo == "i":
        s = {"type": "integer"}
    elif tipo == "s":
        s = {"type": "string", "minLength": 1}
    elif tipo == "f":
        s = {"type": "number", "minimum": 0, "maximum": 1}
    elif tipo == "p":
        s = {"type": "number", "minimum": 0, "maximum": 100}
    else:  # n, v
        s = {"type": "number"}
    if nulo:
        s["type"] = [s["type"], "null"]
        if "enum" in s:
            s["enum"] = s["enum"] + [None]
    return s


def main() -> None:
    pasta = Path(__file__).resolve().parent.parent / "contracts"
    pasta.mkdir(exist_ok=True)
    for nome, cols in ESPEC.items():
        esquema = {
            "$schema": "https://json-schema.org/draft/2020-12/schema",
            "$id": f"hm-recomendacao/{nome}.schema.json",
            "title": f"{nome}.json do painel",
            "x-versao": VERSAO,
            "type": "array",
            "minItems": 1,
            "items": {
                "type": "object",
                "additionalProperties": False,
                "required": list(cols),
                "properties": {c: coluna(t) for c, t in cols.items()},
            },
        }
        (pasta / f"{nome}.schema.json").write_text(
            json.dumps(esquema, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"{len(ESPEC)} contratos gravados em {pasta}")


if __name__ == "__main__":
    main()
