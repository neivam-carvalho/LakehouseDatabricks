# Databricks notebook source
# MAGIC %md
# MAGIC # Demonstracao: uma consulta para cada afirmacao do projeto
# MAGIC Preencha o widget `catalogo` e rode tudo. Cada consulta traz o resultado esperado.

# COMMAND ----------

import json

for nome, padrao in [("catalogo", ""), ("schema_bronze", "bronze"), ("schema_silver", "silver"), ("schema_gold", "gold")]:
    dbutils.widgets.text(nome, padrao)
catalogo = dbutils.widgets.get("catalogo")
bronze, silver, gold = (f"{catalogo}.{dbutils.widgets.get('schema_' + c)}" for c in ("bronze", "silver", "gold"))
resultados = {}


def prova(titulo, esperado, sql):
    df = spark.sql(sql)
    print(titulo, "| esperado:", esperado)
    display(df)
    resultados[titulo] = [r.asDict() for r in df.collect()]


# COMMAND ----------

prova("1. RN-01 tem efeito", "cerca de 22% das interrupcoes ficam fora da silver (menos de 3 minutos)", f"""
SELECT b.n AS bronze, s.n AS silver, b.n - s.n AS descartadas, round(100 * (b.n - s.n) / b.n, 1) AS pct_descartado
FROM (SELECT count(*) AS n FROM {bronze}.interrupcoes) b
CROSS JOIN (SELECT count(*) AS n FROM {silver}.interrupcoes_validas) s
""")

# COMMAND ----------

prova("2. A qualidade tem efeito", "nulo, negativo, acima do limite e duplicata somam bronze menos silver", f"""
WITH b AS (
  SELECT CASE
      WHEN c.consumo_kwh IS NULL THEN 'nulo'
      WHEN c.consumo_kwh < 0 THEN 'negativo'
      WHEN c.consumo_kwh > CASE u.classe_consumo WHEN 'residencial' THEN 170 WHEN 'rural' THEN 435
        WHEN 'comercial' THEN 700 WHEN 'poder_publico' THEN 1800 WHEN 'industrial' THEN 6000 END THEN 'acima do limite'
      ELSE 'valida' END AS motivo
  FROM {bronze}.consumo_diario c
  JOIN {silver}.unidades_consumidoras u USING (id_uc)
),
m AS (SELECT motivo, count(*) AS linhas FROM b GROUP BY motivo),
s AS (SELECT count(*) AS n FROM {silver}.consumo_diario)
SELECT 'bronze' AS etapa, count(*) AS linhas FROM {bronze}.consumo_diario
UNION ALL SELECT 'descarte: ' || motivo, linhas FROM m WHERE motivo <> 'valida'
UNION ALL SELECT 'descarte: duplicata', linhas - n FROM m CROSS JOIN s WHERE motivo = 'valida'
UNION ALL SELECT 'silver', n FROM s
""")

# COMMAND ----------

prova("3. RN-04 e real", "diferenca zero entre a metric view e o calculo pelos insumos", f"""
WITH visao AS (
  SELECT `Conjunto` AS conjunto, `Mes` AS mes, MEASURE(`DEC`) AS dec_metric_view
  FROM {gold}.continuidade_metricas GROUP BY ALL
),
manual AS (
  SELECT nome_conjunto AS conjunto, mes_apuracao AS mes, sum(uc_horas_interrompidas) / sum(total_ucs) AS dec_manual
  FROM {gold}.continuidade_conjunto_mes GROUP BY ALL
)
SELECT conjunto, mes, dec_metric_view, dec_manual, abs(dec_metric_view - dec_manual) AS diferenca
FROM visao JOIN manual USING (conjunto, mes)
WHERE mes = (SELECT max(mes_apuracao) FROM {gold}.continuidade_conjunto_mes)
ORDER BY conjunto
""")

# COMMAND ----------

prova("4. Os dois eixos funcionam", "UCs caem mais de 30% enquanto o conjunto varia menos de 10%", f"""
SELECT id_uc, bairro, nome_conjunto, round(100 * variacao_da_uc, 1) AS variacao_uc_pct,
  round(100 * variacao_do_conjunto, 2) AS variacao_conjunto_pct, sinal_violacao_recente
FROM {gold}.prioridade_inspecao_uc
WHERE prioridade_inspecao = 'alta'
ORDER BY variacao_da_uc
""")

# COMMAND ----------

prova("5. A anonimizacao funciona",
      "silver com [MASCARADO]. Na bronze, [RESTRITO] para quem esta fora do grupo atendimento", f"""
SELECT b.id_chamado, b.transcricao AS bronze, s.transcricao_anonimizada AS silver
FROM {bronze}.chamados b
JOIN {silver}.chamados_anonimizados s USING (id_chamado)
WHERE s.transcricao_anonimizada LIKE '%CPF [MASCARADO]%'
ORDER BY b.id_chamado
LIMIT 1
""")

# COMMAND ----------

prova("6. O evento narrativo esta la", "na noite da cascata os chamados ficam muito acima da media da mesma hora", f"""
WITH noite AS (
  SELECT data_evento AS dia FROM {silver}.interrupcoes_validas
  GROUP BY data_evento ORDER BY sum(uc_horas_interrompidas) DESC LIMIT 1
),
horas AS (
  SELECT dia, explode(sequence(dia + INTERVAL 21 HOURS, dia + INTERVAL 25 HOURS, INTERVAL 1 HOUR)) AS hora FROM noite
),
dias AS (SELECT count(DISTINCT data) AS n FROM {gold}.painel_operacional_dia)
SELECT h.hora,
  count_if(date_trunc('HOUR', c.abertura) = h.hora) AS chamados_na_noite,
  round(count_if(date_trunc('HOUR', c.abertura) <> h.hora) / (max(d.n) - 1), 3) AS media_outros_dias
FROM horas h
CROSS JOIN dias d
JOIN {silver}.chamados_enriquecidos c ON hour(c.abertura) = hour(h.hora)
GROUP BY h.hora
ORDER BY h.hora
""")

# COMMAND ----------

prova("7. A tendencia esta la", "consumo cresce cerca de 30% a cada 12 meses", f"""
WITH fim AS (SELECT max(data) AS d FROM {silver}.consumo_diario),
ano AS (
  -- Periodos de 12 meses terminados no ultimo dia: os anos civis das pontas sao incompletos.
  SELECT floor(months_between(fim.d, c.data) / 12) AS atras, min(c.data) AS de, max(c.data) AS ate,
    sum(c.consumo_kwh) AS kwh
  FROM {silver}.consumo_diario c CROSS JOIN fim
  GROUP BY 1
)
SELECT de, ate, round(kwh / 1e6, 1) AS gwh, round(100 * (kwh / lag(kwh) OVER (ORDER BY de) - 1), 1) AS crescimento_pct
FROM ano ORDER BY de
""")

# COMMAND ----------

prova("8. A sazonalidade esta la", "dezembro a marco com quase o dobro dos demais meses", f"""
SELECT mes, chamados,
  round(chamados / avg(CASE WHEN mes BETWEEN 4 AND 11 THEN chamados END) OVER (), 2) AS vezes_fora_do_verao
FROM (SELECT month(data_chamado) AS mes, count(*) AS chamados FROM {silver}.chamados_enriquecidos GROUP BY 1)
ORDER BY mes
""")

# COMMAND ----------

dbutils.notebook.exit(json.dumps(resultados, default=str, ensure_ascii=False))
