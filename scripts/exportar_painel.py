"""Exporta os JSON do painel a partir da gold do Databricks (fase 5, decisões nº 36 e 37).

Uso (PowerShell, na pasta do projeto):
    $env:DATABRICKS_CONFIG_PROFILE = "<perfil do Databricks CLI>"
    .\\venv\\Scripts\\python.exe scripts\\exportar_painel.py

O que faz, nesta ordem:
1. Roda cada SQL de sql/gold/export/ no SQL warehouse (o SQL só renomeia, arredonda e ordena).
2. Valida cada resultado: contrato (contracts/<nome>.schema.json), grão sem repetição (config/painel.yaml) e linhas > 0.
3. Grava tudo numa pasta temporária, com manifest.json (commit, data, versão Delta de cada tabela lida).
4. Só se TUDO passar, troca a pasta site/data pela nova. Se algo falhar, sai com código 1 e a pasta antiga fica.
Login: o do Databricks CLI (perfil na variável DATABRICKS_CONFIG_PROFILE). Nenhum token passa por aqui.
"""
from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

import yaml
from jsonschema import Draft202012Validator

RAIZ = Path(__file__).resolve().parent.parent
SQL_DIR = RAIZ / "sql" / "gold" / "export"
CONTRATOS = RAIZ / "contracts"
INTEIROS = {"BYTE", "SHORT", "INT", "LONG"}
NUMEROS = {"FLOAT", "DOUBLE", "DECIMAL"}


class ErroExportacao(Exception):
    pass


def ler_sql(nome: str) -> tuple[str, str]:
    texto = (SQL_DIR / f"{nome}.sql").read_text(encoding="utf-8")
    fonte = re.search(r"Fonte:\s*(hm\.gold\.\w+)", texto)
    if not fonte:
        raise ErroExportacao(f"{nome}.sql: falta o comentário 'Fonte: hm.gold.<tabela>'")
    sql = "\n".join(l for l in texto.splitlines() if not l.strip().startswith("--")).strip().rstrip(";")
    return sql, fonte.group(1)


def converter(valor, tipo: str):
    if valor is None:
        return None
    if tipo in INTEIROS:
        return int(valor)
    if tipo in NUMEROS:
        return float(valor)
    if tipo == "BOOLEAN":
        return valor.lower() == "true"
    return valor


def consultar(w, warehouse_id: str, sql: str) -> list[dict]:
    from databricks.sdk.service.sql import Disposition, Format, StatementState

    r = w.statement_execution.execute_statement(
        statement=sql, warehouse_id=warehouse_id, wait_timeout="50s",
        format=Format.JSON_ARRAY, disposition=Disposition.INLINE)
    while r.status.state in (StatementState.PENDING, StatementState.RUNNING):
        time.sleep(3)
        r = w.statement_execution.get_statement(r.statement_id)
    if r.status.state != StatementState.SUCCEEDED:
        erro = r.status.error.message if r.status.error else r.status.state
        raise ErroExportacao(f"consulta falhou: {erro}")
    colunas = [(c.name, c.type_name.value if c.type_name else "STRING") for c in r.manifest.schema.columns]
    linhas = list(r.result.data_array or []) if r.result else []
    proximo = r.result.next_chunk_index if r.result else None
    while proximo is not None:
        parte = w.statement_execution.get_statement_result_chunk_n(r.statement_id, proximo)
        linhas.extend(parte.data_array or [])
        proximo = parte.next_chunk_index
    return [{n: converter(v, t) for (n, t), v in zip(colunas, linha)} for linha in linhas]


def validar(nome: str, linhas: list[dict], grao: list[str]) -> None:
    contrato = json.loads((CONTRATOS / f"{nome}.schema.json").read_text(encoding="utf-8"))
    erros = sorted(Draft202012Validator(contrato).iter_errors(linhas), key=lambda e: list(e.path))
    if erros:
        e = erros[0]
        raise ErroExportacao(f"{nome}: {len(erros)} erro(s) de contrato; 1º em {list(e.path)}: {e.message}")
    chaves = [tuple(l[c] for c in grao) for l in linhas]
    if len(chaves) != len(set(chaves)):
        raise ErroExportacao(f"{nome}: grão {grao} repetido ({len(chaves) - len(set(chaves))} linhas a mais)")


def versao_delta(w, warehouse_id: str, tabela: str) -> int:
    linhas = consultar(w, warehouse_id, f"DESCRIBE HISTORY {tabela} LIMIT 1")
    return int(linhas[0]["version"])


def commit_atual() -> str:
    try:
        return subprocess.run(["git", "rev-parse", "--short", "HEAD"], cwd=RAIZ, capture_output=True,
                              text=True, check=True).stdout.strip()
    except (OSError, subprocess.CalledProcessError):
        return "desconhecido"


def exportar(arquivos: dict[str, list[str]], destino: Path, w=None, warehouse_id: str | None = None,
             buscar=None) -> dict:
    """Gera os JSON em uma pasta temporária e troca `destino` só se tudo passar.

    `buscar(nome, sql) -> linhas` pode substituir a consulta ao Databricks (usado nos testes).
    """
    temp = destino.with_name(destino.name + ".tmp")
    if temp.exists():
        shutil.rmtree(temp)
    temp.mkdir(parents=True)
    manifest = {"gerado_em": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
                "commit": commit_atual(), "versao_contrato": None, "arquivos": {}}
    try:
        for nome, grao in arquivos.items():
            sql, fonte = ler_sql(nome)
            linhas = buscar(nome, sql) if buscar else consultar(w, warehouse_id, sql)
            validar(nome, linhas, grao)
            conteudo = json.dumps(linhas, ensure_ascii=False, separators=(",", ":"))
            (temp / f"{nome}.json").write_text(conteudo, encoding="utf-8")
            contrato = json.loads((CONTRATOS / f"{nome}.schema.json").read_text(encoding="utf-8"))
            manifest["versao_contrato"] = contrato["x-versao"]
            manifest["arquivos"][nome] = {
                "linhas": len(linhas), "bytes": len(conteudo.encode("utf-8")), "fonte": fonte,
                "versao_delta": None if buscar else versao_delta(w, warehouse_id, fonte)}
            print(f"  ok  {nome:<16} {len(linhas):>6} linhas  {len(conteudo.encode('utf-8')) / 1024:>7.1f} KB")
        (temp / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    except Exception:
        shutil.rmtree(temp, ignore_errors=True)
        raise
    antiga = destino.with_name(destino.name + ".old")
    if antiga.exists():
        shutil.rmtree(antiga)
    if destino.exists():
        destino.rename(antiga)
    temp.rename(destino)
    shutil.rmtree(antiga, ignore_errors=True)
    return manifest


def main() -> int:
    config = yaml.safe_load((RAIZ / "config" / "painel.yaml").read_text(encoding="utf-8"))["exportacao"]
    if not os.environ.get("DATABRICKS_CONFIG_PROFILE"):
        print("Defina DATABRICKS_CONFIG_PROFILE com o nome do perfil do Databricks CLI.", file=sys.stderr)
        return 1
    from databricks.sdk import WorkspaceClient

    w = WorkspaceClient()
    warehouse_id = os.environ.get("HM_WAREHOUSE_ID") or next(iter(w.warehouses.list())).id
    print("Exportando o painel:")
    try:
        m = exportar(config["arquivos"], RAIZ / config["pasta"], w, warehouse_id)
    except Exception as e:  # noqa: BLE001 - qualquer falha mantém a pasta antiga
        print(f"FALHOU, pasta antiga mantida: {e}", file=sys.stderr)
        return 1
    print(f"Pronto: {len(m['arquivos'])} arquivos em {config['pasta']} (commit {m['commit']}).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
