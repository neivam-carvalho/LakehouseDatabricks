CREATE OR REFRESH MATERIALIZED VIEW ${catalogo}.${schema_silver}.consumo_diario
TBLPROPERTIES ('delta.feature.timestampNtz' = 'supported')
AS SELECT
  c.id_uc, c.data, c.consumo_kwh, c.horas_com_leitura, c.sinal_violacao_medidor, c.origem, c.ingerido_em,
  u.id_conjunto, u.nome_conjunto, u.municipio, u.bairro, u.classe_consumo
FROM ${catalogo}.${schema_bronze}.consumo_diario c
JOIN ${catalogo}.${schema_silver}.unidades_consumidoras u USING (id_uc)
WHERE c.consumo_kwh IS NOT NULL
  AND c.consumo_kwh >= 0
  -- Limite fisico diario (kWh) por tipo de ligacao, definido por quem recebe a telemetria.
  AND c.consumo_kwh <= CASE u.classe_consumo
        WHEN 'residencial'   THEN 170
        WHEN 'rural'         THEN 435
        WHEN 'comercial'     THEN 700
        WHEN 'poder_publico' THEN 1800
        WHEN 'industrial'    THEN 6000
      END
QUALIFY row_number() OVER (PARTITION BY c.id_uc, c.data ORDER BY c.ingerido_em DESC) = 1;

-- Janela recente de 30 dias contra os 90 imediatamente anteriores. A carga cresce ~30% ao ano:
-- comparar com todo o historico acusaria alta em toda UC.
-- A ancora e o maior dia do dado, nunca current_date().
CREATE OR REFRESH MATERIALIZED VIEW ${catalogo}.${schema_silver}.baseline_consumo
AS WITH janelas AS (
  SELECT c.*, c.data > date_sub(r.fim, 30) AS recente
  FROM ${catalogo}.${schema_silver}.consumo_diario c
  CROSS JOIN (SELECT max(data) AS fim FROM ${catalogo}.${schema_silver}.consumo_diario) r
  WHERE c.data > date_sub(r.fim, 120)
),
por_uc AS (
  SELECT
    id_uc, id_conjunto, nome_conjunto, bairro, classe_consumo,
    avg(consumo_kwh) FILTER (WHERE NOT recente) AS consumo_medio_baseline_kwh,
    avg(consumo_kwh) FILTER (WHERE recente)     AS consumo_medio_recente_kwh,
    count_if(NOT recente)                       AS dias_no_baseline,
    count_if(recente)                           AS dias_no_periodo_recente,
    coalesce(bool_or(sinal_violacao_medidor) FILTER (WHERE recente), false) AS sinal_violacao_recente
  FROM janelas
  GROUP BY ALL
),
por_conjunto AS (
  SELECT
    id_conjunto,
    avg(consumo_kwh) FILTER (WHERE recente) / avg(consumo_kwh) FILTER (WHERE NOT recente) - 1 AS variacao_do_conjunto
  FROM janelas
  GROUP BY id_conjunto
)
SELECT
  u.*,
  u.consumo_medio_recente_kwh / u.consumo_medio_baseline_kwh - 1 AS variacao_da_uc,
  c.variacao_do_conjunto
FROM por_uc u
JOIN por_conjunto c USING (id_conjunto);
