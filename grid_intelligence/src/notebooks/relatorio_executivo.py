# Databricks notebook source
# MAGIC %md
# MAGIC # Relatorio executivo (RF-08)
# MAGIC O que aconteceu em um municipio nas ultimas 24 horas e o que precisa de acao hoje.
# MAGIC Le apenas a camada gold (RN-13). Com `usar_ia = false`, o texto sai de um gabarito (RF-09):
# MAGIC os numeros sao os mesmos, muda a prosa.

# COMMAND ----------

from datetime import timedelta

for nome, padrao in [("catalogo", ""), ("schema_gold", "gold"), ("municipio", "Campinas"), ("usar_ia", "true")]:
    dbutils.widgets.text(nome, padrao)
municipio = dbutils.widgets.get("municipio")
usar_ia = dbutils.widgets.get("usar_ia").lower() == "true"
spark.sql(f"USE {dbutils.widgets.get('catalogo')}.{dbutils.widgets.get('schema_gold')}")


def consulta(sql, **args):
    return spark.sql(sql, args=args).collect()


def num(valor, casas=0):
    return f"{valor:.{casas}f}".replace(".", ",")


# COMMAND ----------

# O dia de referencia e o ultimo com movimento no painel, nunca current_date().
fim = consulta("SELECT max(data) AS d FROM painel_operacional_dia WHERE qtd_interrupcoes > 0 OR qtd_chamados > 0")[0].d
if fim is None:
    raise ValueError("painel_operacional_dia sem movimento. Confira se o pipeline rodou e se o volume tem os arquivos.")
# 24 horas cruzam a noite: o dia anterior entra junto.
inicio = fim - timedelta(days=1)

operacao = consulta(
    """
    WITH media AS (
      SELECT id_conjunto, avg(qtd_chamados) AS media_30d
      FROM painel_operacional_dia
      WHERE data BETWEEN date_sub(:inicio, 30) AND date_sub(:inicio, 1)
      GROUP BY id_conjunto
    )
    SELECT p.*, m.media_30d
    FROM painel_operacional_dia p
    JOIN media m USING (id_conjunto)
    WHERE p.municipio = :municipio AND p.data BETWEEN :inicio AND :fim
    ORDER BY p.data, p.nome_conjunto
    """,
    municipio=municipio, inicio=inicio, fim=fim,
)
if not any(o.qtd_interrupcoes or o.qtd_chamados for o in operacao):
    raise ValueError(
        f"Sem movimento para '{municipio}' entre {inicio} e {fim}. "
        "Confira a grafia do municipio (sem acento) na coluna municipio de painel_operacional_dia."
    )

continuidade = consulta(
    """
    SELECT `Conjunto` AS conjunto, MEASURE(`DEC`) AS dec, MEASURE(`FEC`) AS fec
    FROM continuidade_metricas
    WHERE `Municipio` = :municipio AND `Mes` = date_trunc('MONTH', :fim)
    GROUP BY ALL
    ORDER BY conjunto
    """,
    municipio=municipio, fim=fim,
)
bairros = consulta(
    """
    SELECT bairro, nome_conjunto, count(*) AS ucs
    FROM prioridade_inspecao_uc
    WHERE prioridade_inspecao = 'alta'
      AND id_conjunto IN (SELECT id_conjunto FROM painel_operacional_dia WHERE municipio = :municipio)
    GROUP BY ALL
    ORDER BY ucs DESC
    """,
    municipio=municipio,
)
clientes = consulta(
    """
    SELECT count(*) AS total,
      count_if(to_date(ultimo_chamado_em) >= :inicio) AS no_periodo,
      array_join(sort_array(collect_list(CASE WHEN to_date(ultimo_chamado_em) >= :inicio THEN id_cliente END)), ', ') AS ids
    FROM saude_cliente
    WHERE risco_ouvidoria = 'alto'
      AND id_conjunto IN (SELECT id_conjunto FROM painel_operacional_dia WHERE municipio = :municipio)
    """,
    municipio=municipio, inicio=inicio,
)[0]

# COMMAND ----------

aconteceu, impacto, acao = [], [], []
for o in operacao:
    rede = f"{o.qtd_interrupcoes} interrupcoes"
    if o.qtd_interrupcoes:
        rede += (f" ({num(o.uc_horas_interrompidas)} horas-UC, maior de {num(o.maior_interrupcao_horas, 1)} h, "
                 f"causa {o.causa_predominante})")
    aconteceu.append(
        f"- {o.data:%d/%m} {o.nome_conjunto}: {rede}; {o.qtd_chamados} chamados "
        f"(media de 30 dias: {num(o.media_30d, 1)}), {o.qtd_chamados_negativos} negativos, "
        f"{o.qtd_chamados_risco_saude} com risco a saude; consumo {num(o.consumo_total_kwh)} kWh."
    )
for c in continuidade:
    impacto.append(f"- {c.conjunto}, mes {fim:%m/%Y}: DEC {num(c.dec, 2)} h, FEC {num(c.fec, 2)}.")

for o in operacao:
    if o.data == fim:
        acao.append(f"- {o.nome_conjunto}: {o.acao_recomendada}.")
acao += [f"- Inspecao em {b.bairro} ({b.nome_conjunto}): {b.ucs} UCs em prioridade alta." for b in bairros]
acao.append(
    f"- Ouvidoria: {clientes.total} clientes em risco alto; {clientes.no_periodo} ligaram no periodo"
    + (f" ({clientes.ids})." if clientes.no_periodo else ".")
)

fatos = "\n".join(
    [f"{municipio}, {inicio:%d/%m/%Y} a {fim:%d/%m/%Y}", "", "O que aconteceu", *aconteceu,
     "", "Impacto em numeros", *impacto, "", "O que precisa de acao", *acao]
)

# COMMAND ----------

if usar_ia:
    pedido = (
        "Escreva um relatorio executivo em portugues do Brasil, com no maximo 250 palavras, em tres partes: "
        "o que aconteceu, impacto em numeros, o que precisa de acao. Tom direto, sem adjetivos de marketing. "
        "1) Use exclusivamente os numeros fornecidos. Nao estime, nao arredonde, nao invente valor, "
        "Nunca some, totalize nem calcule numeros novos: cada dia e cada conjunto ficam separados. "
        "Mantenha todos os itens e todos os numeros dos dados, inclusive a media de 30 dias ao lado de cada "
        "contagem de chamados e o consumo. "
        "2) UCs com consumo atipico sao prioridade de inspecao. Nunca escreva fraude, furto, roubo "
        "ou irregularidade.\n\nDados:\n" + fatos
    )
    relatorio = consulta("SELECT ai_gen(:pedido) AS texto", pedido=pedido)[0].texto
else:
    relatorio = fatos

print(relatorio)

# COMMAND ----------

dbutils.notebook.exit(relatorio)
