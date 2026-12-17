"""Cria ou atualiza o Job do pipeline no Databricks a partir de jobs/pipeline_hm.json (decisão nº 48).

1. Envia ao workspace (pasta RAIZ) cada SQL e notebook que o Job usa: SQL como arquivo, notebook como código-fonte.
2. Troca {{raiz}} e {{warehouse_id}} na definição e cria o Job (ou substitui a definição do Job com o mesmo nome).
3. Com --rodar, dispara o Job; com --so TAREFA [TAREFA ...], roda só essas tarefas, na ordem do Job.

Uso (PowerShell, na raiz do projeto, com o login do Databricks CLI):
    $env:DATABRICKS_CONFIG_PROFILE = "<perfil>"
    .\\venv\\Scripts\\python.exe scripts\\criar_job.py [--rodar] [--so rotulos candidatos ...]
O warehouse é o primeiro da conta, ou HM_WAREHOUSE_ID se definido.
"""
import argparse
import json
import os
import sys
from pathlib import Path

RAIZ_LOCAL = Path(__file__).resolve().parents[1]
RAIZ = "/Workspace/Shared/hm-recomendacao/pipeline"
DEFINICAO = RAIZ_LOCAL / "jobs" / "pipeline_hm.json"


def arquivos(definicao: dict) -> list[str]:
    """Caminhos relativos (sem extensão para notebook) usados pelas tarefas."""
    saida = []
    for t in definicao["tasks"]:
        if "sql_task" in t:
            saida.append(t["sql_task"]["file"]["path"].replace("{{raiz}}/", ""))
        else:
            saida.append(t["notebook_task"]["notebook_path"].replace("{{raiz}}/", ""))
    return saida


def preencher(definicao: dict, warehouse_id: str) -> dict:
    texto = json.dumps(definicao).replace("{{raiz}}", RAIZ).replace("{{warehouse_id}}", warehouse_id)
    return json.loads(texto)


def main() -> int:
    p = argparse.ArgumentParser()
    p.add_argument("--rodar", action="store_true")
    p.add_argument("--so", nargs="*", default=None, help="chaves das tarefas a rodar")
    args = p.parse_args()
    if not os.environ.get("DATABRICKS_CONFIG_PROFILE"):
        print("Defina DATABRICKS_CONFIG_PROFILE com o nome do perfil do Databricks CLI.", file=sys.stderr)
        return 1
    from databricks.sdk import WorkspaceClient
    from databricks.sdk.service.jobs import JobSettings
    from databricks.sdk.service.workspace import ImportFormat, Language

    w = WorkspaceClient()
    warehouse_id = os.environ.get("HM_WAREHOUSE_ID") or next(iter(w.warehouses.list())).id
    definicao = json.loads(DEFINICAO.read_text(encoding="utf-8"))
    if args.so:
        chaves = {t["task_key"] for t in definicao["tasks"]}
        desconhecidas = set(args.so) - chaves
        if desconhecidas:
            print(f"Tarefas que não existem no Job: {sorted(desconhecidas)}", file=sys.stderr)
            return 1

    for rel in arquivos(definicao):
        destino = f"{RAIZ}/{rel}"
        w.workspace.mkdirs(destino.rsplit("/", 1)[0])
        if rel.endswith(".sql"):
            w.workspace.upload(destino, (RAIZ_LOCAL / rel).read_bytes(), format=ImportFormat.RAW, overwrite=True)
        else:
            w.workspace.upload(destino, (RAIZ_LOCAL / f"{rel}.py").read_bytes(), format=ImportFormat.SOURCE,
                               language=Language.PYTHON, overwrite=True)
    print(f"Enviados {len(arquivos(definicao))} arquivos para {RAIZ}.")

    config = JobSettings.from_dict(preencher(definicao, warehouse_id))
    existentes = [j for j in w.jobs.list(name=definicao["name"])]
    if existentes:
        job_id = existentes[0].job_id
        w.jobs.reset(job_id=job_id, new_settings=config)
        print(f"Job atualizado: {job_id}")
    else:
        job_id = w.jobs.create(**{k: getattr(config, k) for k in ("name", "description", "max_concurrent_runs", "tasks")}).job_id
        print(f"Job criado: {job_id}")

    if args.rodar:
        run = w.jobs.run_now(job_id=job_id, only=args.so or None)
        print(f"Rodada disparada: run_id {run.run_id}" + (f" (só {', '.join(args.so)})" if args.so else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main())
