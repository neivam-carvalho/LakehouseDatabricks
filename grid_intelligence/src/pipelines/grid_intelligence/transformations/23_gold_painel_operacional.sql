-- Os tres blocos sao agregados em separado e unidos por FULL OUTER JOIN:
-- dia com interrupcao e sem chamado existe, e o contrario tambem.
CREATE OR REFRESH MATERIALIZED VIEW ${catalogo}.${schema_gold}.painel_operacional_dia (
  id_conjunto STRING COMMENT 'Codigo do conjunto',
  data DATE COMMENT 'Dia da operacao',
  nome_conjunto STRING COMMENT 'Nome do conjunto',
  municipio STRING COMMENT 'Municipio',
  total_ucs BIGINT COMMENT 'Unidades consumidoras do conjunto',
  qtd_interrupcoes BIGINT COMMENT 'Interrupcoes de 3 minutos ou mais no dia',
  ucs_afetadas BIGINT COMMENT 'Soma de UCs afetadas pelas interrupcoes do dia',
  uc_horas_interrompidas DOUBLE COMMENT 'Horas sem fornecimento vezes UCs afetadas',
  qtd_chamados BIGINT COMMENT 'Ligacoes recebidas no dia',
  qtd_chamados_risco_saude BIGINT COMMENT 'Ligacoes com risco a saude ou seguranca',
  qtd_mencoes_ouvidoria BIGINT COMMENT 'Ligacoes que citaram ouvidoria ou orgao de defesa',
  consumo_total_kwh DOUBLE COMMENT 'Energia medida no dia',
  ucs_com_leitura BIGINT COMMENT 'Unidades consumidoras com leitura valida no dia',
  ucs_prioridade_alta BIGINT COMMENT 'UCs do conjunto em prioridade alta hoje. Retrato atual, igual em todos os dias',
  ucs_prioridade_media BIGINT COMMENT 'UCs do conjunto em prioridade media hoje. Retrato atual, igual em todos os dias',
  acao_recomendada STRING COMMENT 'Primeira acao para o gestor de operacoes',
  maior_interrupcao_horas DOUBLE COMMENT 'Duracao em horas da pior interrupcao do dia',
  causa_predominante STRING COMMENT 'Causa mais frequente das interrupcoes do dia',
  qtd_chamados_negativos BIGINT COMMENT 'Ligacoes com tom de insatisfacao'
)
COMMENT 'O que aconteceu no dia e o que precisa de acao? Uma linha por conjunto e dia'
AS WITH rede AS (
  SELECT id_conjunto, data_evento AS data,
    count(*) AS qtd_interrupcoes,
    sum(qtd_ucs_afetadas) AS ucs_afetadas,
    sum(uc_horas_interrompidas) AS uc_horas_interrompidas,
    max(duracao_horas) AS maior_interrupcao_horas,
    mode(causa, true) AS causa_predominante
  FROM ${catalogo}.${schema_silver}.interrupcoes_validas
  GROUP BY ALL
),
atendimento AS (
  SELECT id_conjunto, data_chamado AS data,
    count(*) AS qtd_chamados,
    count_if(sentimento = 'negative') AS qtd_chamados_negativos,
    count_if(risco_a_saude) AS qtd_chamados_risco_saude,
    count_if(ameacou_ouvidoria) AS qtd_mencoes_ouvidoria
  FROM ${catalogo}.${schema_silver}.chamados_enriquecidos
  GROUP BY ALL
),
consumo AS (
  SELECT id_conjunto, data, sum(consumo_kwh) AS consumo_total_kwh, count(*) AS ucs_com_leitura
  FROM ${catalogo}.${schema_silver}.consumo_diario
  GROUP BY ALL
),
cadastro AS (
  SELECT id_conjunto, nome_conjunto, municipio, count(*) AS total_ucs
  FROM ${catalogo}.${schema_silver}.unidades_consumidoras
  GROUP BY ALL
),
inspecao AS (
  SELECT id_conjunto,
    count_if(prioridade_inspecao = 'alta') AS ucs_prioridade_alta,
    count_if(prioridade_inspecao = 'media') AS ucs_prioridade_media
  FROM ${catalogo}.${schema_gold}.prioridade_inspecao_uc
  GROUP BY id_conjunto
),
dia AS (
  SELECT * FROM rede
  FULL OUTER JOIN atendimento USING (id_conjunto, data)
  FULL OUTER JOIN consumo USING (id_conjunto, data)
)
SELECT
  d.id_conjunto, d.data, c.nome_conjunto, c.municipio, c.total_ucs,
  coalesce(d.qtd_interrupcoes, 0) AS qtd_interrupcoes,
  coalesce(d.ucs_afetadas, 0) AS ucs_afetadas,
  coalesce(d.uc_horas_interrompidas, 0) AS uc_horas_interrompidas,
  coalesce(d.qtd_chamados, 0) AS qtd_chamados,
  coalesce(d.qtd_chamados_risco_saude, 0) AS qtd_chamados_risco_saude,
  coalesce(d.qtd_mencoes_ouvidoria, 0) AS qtd_mencoes_ouvidoria,
  d.consumo_total_kwh,
  coalesce(d.ucs_com_leitura, 0) AS ucs_com_leitura,
  coalesce(i.ucs_prioridade_alta, 0) AS ucs_prioridade_alta,
  coalesce(i.ucs_prioridade_media, 0) AS ucs_prioridade_media,
  CASE
    WHEN d.qtd_chamados_risco_saude > 0 THEN 'Atender pessoas em risco'
    WHEN d.qtd_mencoes_ouvidoria > 0 THEN 'Retornar clientes que citaram a ouvidoria'
    WHEN d.qtd_interrupcoes > 0 THEN 'Acompanhar o impacto na rede'
    WHEN i.ucs_prioridade_alta > 0 THEN 'Programar inspecao tecnica'
    ELSE 'Sem acao'
  END AS acao_recomendada,
  coalesce(d.maior_interrupcao_horas, 0) AS maior_interrupcao_horas,
  d.causa_predominante,
  coalesce(d.qtd_chamados_negativos, 0) AS qtd_chamados_negativos
FROM dia d
LEFT JOIN cadastro c USING (id_conjunto)
LEFT JOIN inspecao i USING (id_conjunto);
