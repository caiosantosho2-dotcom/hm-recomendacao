"""Testes da exportação do painel (fase 5). Sem Databricks: a consulta é trocada por linhas feitas à mão.

Rodar: .\\venv\\Scripts\\python.exe -m unittest discover -s tests -v
"""
import json
import re
import sys
import tempfile
import unittest
from pathlib import Path

RAIZ = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(RAIZ / "scripts"))
from exportar_painel import ErroExportacao, exportar  # noqa: E402

BOA = [{"periodo": "ultimas_4s", "semanas": 4, "data_ini": "2020-08-26", "data_fim": "2020-09-22",
        "data_ini_aa": "2019-08-28", "data_fim_aa": "2019-09-24"}]


class TestExportacao(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.destino = Path(self.tmp.name) / "data"
        self.destino.mkdir()
        (self.destino / "antigo.json").write_text("[1]", encoding="utf-8")

    def tearDown(self):
        self.tmp.cleanup()

    def rodar(self, linhas):
        return exportar({"periodos": ["periodo"]}, self.destino, buscar=lambda nome, sql: linhas)

    def pasta_antiga_intacta(self):
        self.assertEqual((self.destino / "antigo.json").read_text(encoding="utf-8"), "[1]")
        self.assertFalse(self.destino.with_name("data.tmp").exists())

    def test_contrato_falhando_mantem_pasta_antiga(self):
        ruim = [dict(BOA[0], semanas="quatro")]
        with self.assertRaises(ErroExportacao):
            self.rodar(ruim)
        self.pasta_antiga_intacta()

    def test_coluna_a_mais_falha(self):
        with self.assertRaises(ErroExportacao):
            self.rodar([dict(BOA[0], extra=1)])
        self.pasta_antiga_intacta()

    def test_arquivo_vazio_falha(self):
        with self.assertRaises(ErroExportacao):
            self.rodar([])
        self.pasta_antiga_intacta()

    def test_grao_repetido_falha(self):
        with self.assertRaises(ErroExportacao):
            self.rodar(BOA + BOA)
        self.pasta_antiga_intacta()

    def test_sucesso_troca_pasta_e_grava_manifest(self):
        m = self.rodar(BOA)
        self.assertFalse((self.destino / "antigo.json").exists())
        self.assertEqual(json.loads((self.destino / "periodos.json").read_text(encoding="utf-8")), BOA)
        manifest = json.loads((self.destino / "manifest.json").read_text(encoding="utf-8"))
        self.assertEqual(manifest["arquivos"]["periodos"]["linhas"], 1)
        self.assertEqual(manifest["arquivos"]["periodos"]["fonte"], "hm.gold.dim_periodo")
        self.assertEqual(m["versao_contrato"], "1.0.0")


class TestSqlDeExportacao(unittest.TestCase):
    def test_sem_conta_nos_sql_de_exportacao(self):
        proibido = re.compile(r"\b(sum|count|avg|min|max)\s*\(|/", re.IGNORECASE)
        for arquivo in sorted((RAIZ / "sql" / "gold" / "export").glob("*.sql")):
            codigo = "\n".join(l for l in arquivo.read_text(encoding="utf-8").splitlines() if not l.strip().startswith("--"))
            with self.subTest(arquivo=arquivo.name):
                self.assertIsNone(proibido.search(codigo), f"conta em {arquivo.name}")

    def test_todo_sql_tem_contrato_e_grao(self):
        import yaml
        arquivos = yaml.safe_load((RAIZ / "config" / "painel.yaml").read_text(encoding="utf-8"))["exportacao"]["arquivos"]
        sqls = {p.stem for p in (RAIZ / "sql" / "gold" / "export").glob("*.sql")}
        self.assertEqual(sqls, set(arquivos))
        for nome in arquivos:
            self.assertTrue((RAIZ / "contracts" / f"{nome}.schema.json").exists(), nome)


if __name__ == "__main__":
    unittest.main()
