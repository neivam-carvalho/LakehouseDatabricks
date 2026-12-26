# Grid Intelligence

Plataforma de dados e IA da **Luz do Vale Distribuidora S.A.** (ficticia) no Databricks. Responde a
tres dores: continuidade do fornecimento (DEC e FEC), perdas nao tecnicas (prioridade de inspecao)
e atendimento (risco de reclamacao na ouvidoria).

```
landing/ -> volume raw -> bronze -> silver -> gold -> metric view, dashboard, Genie, relatorio
```

As regras de negocio (RN-xx) estao em [.llm/prd.md](.llm/prd.md).

## Pre-requisitos

- Workspace Databricks com Unity Catalog, serverless e um SQL warehouse
- Databricks CLI 1.0 ou mais novo, autenticada no perfil `grid_intelligence`:
  `databricks auth login --host <URL-DO-WORKSPACE> --profile grid_intelligence`
- Python 3.12 (so para aplicar o Genie space)

Em outro workspace, ajuste em `databricks.yml`: `workspace.host`, o `warehouse_id`
(`databricks warehouses list --profile grid_intelligence`) e o usuario do target `prod`.

## Do zero ao copiloto

Os comandos usam `dev` (catalogo `grid_dev`). Para producao, troque por `prod` e `grid_intelligence`.

```bash
# 1. Catalogo (o bundle nao cria). `databricks catalogs create` falha com Default Storage
databricks experimental aitools tools query --profile grid_intelligence \
  "CREATE CATALOG IF NOT EXISTS grid_dev"
databricks grants update CATALOG grid_dev \
  --json '{"changes":[{"principal":"SEU-EMAIL","add":["ALL_PRIVILEGES"]}]}' \
  --profile grid_intelligence

# 2. Schemas, volume, pipeline, job e dashboard
databricks bundle deploy -t dev --profile grid_intelligence

# 3. Dados
databricks fs cp -r landing dbfs:/Volumes/grid_dev/raw/landing --overwrite --profile grid_intelligence

# 4. Pipeline, column mask, metric view e relatorio executivo
databricks bundle run grid_intelligence_job -t dev --profile grid_intelligence

# 5. Genie space (o copiloto)
python3 src/genie/aplicar.py dev
```

O relatorio aceita outro municipio e o caminho sem IA:

```bash
databricks bundle run grid_intelligence_job -t dev --profile grid_intelligence \
  --params municipio=Valinhos,usar_ia=false
```

As provas de que cada regra tem efeito estao em `src/notebooks/demonstracao.py`: abra no
workspace, preencha o widget `catalogo` e rode tudo.

## Estrutura

| Caminho | Conteudo |
|---|---|
| `databricks.yml` | Targets, catalogo e warehouse |
| `resources/` | Schemas, volume, pipeline, job e dashboard |
| `src/pipelines/` | Transformacoes: `0x` bronze, `1x` silver, `2x` gold |
| `src/sql/` | Column mask e metric view (a definicao de DEC e FEC) |
| `src/notebooks/` | Relatorio executivo e demonstracao |
| `src/dashboards/` | Dashboard AI/BI |
| `src/genie/` | Definicao do Genie space e script que a aplica |
| `landing/` | Dados sinteticos em parquet |
| `prompts/` | Os prompts que construiram o projeto |

## Regras que valem repetir

- **DEC e FEC tem uma unica definicao**: a metric view `gold.continuidade_metricas`.
- **A saida de perdas e prioridade de inspecao, nunca acusacao.**
- **Genie e relatorio leem so a gold.**
- **As datas sao ancoradas no ultimo dia com movimento**, nunca em `current_date()`.
- Interrupcao com menos de 3 minutos fica na bronze e nao entra no indicador.

## Limitacoes

- `bronze.chamados` e mascarada depois do pipeline. Um full refresh avulso derruba a mascara ate o
  proximo job.
- Quem esta fora do grupo de conta `atendimento` ve `[RESTRITO]`. O arquivo no volume nao e
  mascarado: o acesso a ele e pelo grant do volume.
- O texto dos chamados e tratado por regra de texto (ver o topo de `13_silver_chamados.sql`).

## Recomecar do zero

> **ATENCAO: comando destrutivo e sem confirmacao.** `CASCADE` apaga schemas, tabelas, volumes e os
> arquivos dentro deles.

```bash
databricks experimental aitools tools query --profile grid_intelligence \
  "DROP CATALOG IF EXISTS grid_dev CASCADE"
```
