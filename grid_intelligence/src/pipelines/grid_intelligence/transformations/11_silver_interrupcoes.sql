CREATE OR REFRESH STREAMING TABLE ${catalogo}.${schema_silver}.interrupcoes_validas
TBLPROPERTIES ('delta.feature.timestampNtz' = 'supported')
AS SELECT
  *,
  to_date(inicio) AS data_evento,
  CAST(date_trunc('MONTH', inicio) AS DATE) AS mes_apuracao,
  duracao_minutos / 60.0 AS duracao_horas,
  duracao_minutos / 60.0 * qtd_ucs_afetadas AS uc_horas_interrompidas,
  causa = 'climatica' AS causa_climatica
FROM STREAM(${catalogo}.${schema_bronze}.interrupcoes)
-- RN-01: abaixo do limiar e o religador atuando (galho na rede, desarme e religamento em segundos).
-- A luz pisca, mas nao e falta de energia. O evento continua na bronze, so nao vira indicador.
WHERE duracao_minutos >= ${duracao_minima_interrupcao_min};
