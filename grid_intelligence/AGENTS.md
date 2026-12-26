# Declarative Automation Bundles Project

This project uses Declarative Automation Bundles (DABs) for deployment. Add project-specific instructions below.

## For AI Agents: Use Databricks AI Tools

**BEFORE any other action, read the `databricks-core` skill.**

It sets you up to work with this project reliably: CLI authentication, profile
selection, data discovery, and the bundle deployment workflow. Without it,
results are often slower and less accurate.

If this skill is not available (Databricks AI Tools are not installed), you can install them for your coding agent in seconds:

```bash
databricks aitools install
```

If the CLI is not installed, see: https://docs.databricks.com/dev-tools/cli/install

---

## Project Instructions

<!-- Add your project-specific instructions, coding conventions, or notes here -->

Leia `.llm/prd.md` antes de mudar regra de negocio. O `README.md` tem a sequencia de comandos.

### Convencoes

- Portugues do Brasil; nomes de entidades, colunas e arquivos sem acentuacao.
- Nenhum catalogo fixado em codigo: `${var.catalog}`. Schema: `${resources.schemas.<camada>.name}`.
- Nenhum modelo de IA fixado em codigo: usar as funcoes `ai_*`.
- Perfil da CLI: `grid_intelligence`, em todo comando.
- Sem expectations nem `CONSTRAINT`: regra de negocio vira `WHERE`. Comentario e `COMMENT` so onde
  ajudam; `COMMENT` de tabela e coluna so na gold e na metric view.
- Validacao extra nao se acrescenta: sugira em uma linha e deixe a pessoa decidir.

### Regras que nao se quebram

- DEC e FEC sao definidos so em `src/sql/metric_view_continuidade.sql`.
- Nenhum rotulo de saida com fraude, furto ou culpa: a saida e prioridade de inspecao.
- Genie, dashboard e relatorio leem a gold. Ancore datas no dado, nunca em `current_date()`.
- Confirme com a pessoa antes de `DROP CATALOG ... CASCADE` ou de full refresh.

### Antes de entregar

```bash
databricks bundle validate --strict -t dev --profile grid_intelligence
uvx ruff check .
```
