-- Guarda so os insumos aditivos. A definicao de DEC e FEC vive na metric view (RN-04).
CREATE OR REFRESH MATERIALIZED VIEW ${catalogo}.${schema_gold}.continuidade_conjunto_mes (
  id_conjunto STRING COMMENT 'Codigo do conjunto, a unidade de agregacao do regulador',
  nome_conjunto STRING COMMENT 'Nome do conjunto',
  municipio STRING COMMENT 'Municipio do conjunto',
  mes_apuracao DATE COMMENT 'Mes de apuracao dos indicadores',
  total_ucs BIGINT COMMENT 'Total de unidades consumidoras do conjunto, denominador de DEC e FEC',
  uc_horas_interrompidas DOUBLE COMMENT 'Soma de horas sem fornecimento vezes UCs afetadas, numerador do DEC',
  uc_interrupcoes BIGINT COMMENT 'Soma de UCs afetadas por interrupcao, numerador do FEC',
  qtd_interrupcoes BIGINT COMMENT 'Quantidade de interrupcoes de 3 minutos ou mais',
  qtd_interrupcoes_climaticas BIGINT COMMENT 'Interrupcoes por causa climatica',
  qtd_interrupcoes_programadas BIGINT COMMENT 'Interrupcoes programadas com aviso previo',
  maior_duracao_horas DOUBLE COMMENT 'Duracao em horas da pior interrupcao do mes'
)
COMMENT 'Estamos dentro do limite regulatorio neste mes? Insumos de continuidade por conjunto e mes. Para DEC e FEC use a metric view continuidade_metricas'
AS SELECT
  c.id_conjunto, c.nome_conjunto, c.municipio, m.mes_apuracao, c.total_ucs,
  coalesce(sum(i.uc_horas_interrompidas), 0) AS uc_horas_interrompidas,
  coalesce(sum(i.qtd_ucs_afetadas), 0)       AS uc_interrupcoes,
  count(i.id_conjunto)                       AS qtd_interrupcoes,
  count_if(i.causa_climatica)                AS qtd_interrupcoes_climaticas,
  count_if(i.tipo = 'programada')            AS qtd_interrupcoes_programadas,
  coalesce(max(i.duracao_horas), 0)          AS maior_duracao_horas
FROM (
  SELECT id_conjunto, nome_conjunto, municipio, count(*) AS total_ucs
  FROM ${catalogo}.${schema_silver}.unidades_consumidoras
  GROUP BY ALL
) c
-- Todo conjunto em todo mes: mes sem interrupcao entra zerado e mantem as UCs no denominador.
CROSS JOIN (
  SELECT DISTINCT mes_apuracao FROM ${catalogo}.${schema_silver}.interrupcoes_validas
) m
LEFT JOIN ${catalogo}.${schema_silver}.interrupcoes_validas i
  ON i.id_conjunto = c.id_conjunto AND i.mes_apuracao = m.mes_apuracao
GROUP BY ALL;
