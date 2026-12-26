"""Cria ou atualiza o Genie space a partir do JSON versionado.

Uso, na raiz do bundle: python3 src/genie/aplicar.py [dev|prod]
Catalogo, schema e warehouse vem do databricks.yml.
"""
import json
import subprocess
import sys
from pathlib import Path

PERFIL = "grid_intelligence"


def cli(*args):
    r = subprocess.run(["databricks", *args, "--profile", PERFIL, "-o", "json"], check=False, capture_output=True, text=True)
    if r.returncode:
        sys.exit(r.stderr or r.stdout)
    return json.loads(r.stdout)


target = sys.argv[1] if len(sys.argv) > 1 else "dev"
bundle = cli("bundle", "validate", "-t", target)

definicao = Path(__file__).with_name("copiloto_operacoes.genie.json").read_text()
definicao = definicao.replace("${catalogo}", bundle["variables"]["catalog"]["value"])
definicao = definicao.replace("${schema_gold}", bundle["resources"]["schemas"]["gold"]["name"])

titulo = f"Grid Intelligence - Copiloto de operacoes ({target})"
corpo = {
    "title": titulo,
    "description": "Perguntas de diretoria sobre a operacao da Luz do Vale. Le apenas a camada gold.",
    "warehouse_id": bundle["variables"]["warehouse_id"]["value"],
    "serialized_space": definicao,
}

existentes, pagina = [], {}
while True:
    resposta = cli("genie", "list-spaces", *(["--page-token", pagina["t"]] if pagina else []))
    existentes += [s["space_id"] for s in resposta.get("spaces", []) if s["title"] == titulo]
    if not resposta.get("next_page_token"):
        break
    pagina = {"t": resposta["next_page_token"]}

if existentes:
    space = cli("genie", "update-space", existentes[0], "--json", json.dumps(corpo))
    print("atualizado", space["space_id"])
else:
    space = cli("genie", "create-space", "--json", json.dumps(corpo))
    print("criado", space["space_id"])
