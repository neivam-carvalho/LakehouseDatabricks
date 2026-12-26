-- Grao cliente, nao UC: quem reclama na ouvidoria e a pessoa, que pode ter varias UCs.
CREATE OR REFRESH MATERIALIZED VIEW ${catalogo}.${schema_gold}.saude_cliente (
  id_cliente STRING COMMENT 'Cliente, que pode ter varias unidades consumidoras',
  id_conjunto STRING COMMENT 'Conjunto do chamado mais recente',
  nome_conjunto STRING COMMENT 'Nome do conjunto do chamado mais recente',
  bairro STRING COMMENT 'Bairro do chamado mais recente',
  qtd_chamados BIGINT COMMENT 'Total de ligacoes do cliente em todo o historico',
  qtd_ucs_com_chamado BIGINT COMMENT 'Unidades consumidoras do cliente que geraram chamado',
  qtd_chamados_negativos BIGINT COMMENT 'Chamados com tom de insatisfacao',
  proporcao_negativa DOUBLE COMMENT 'Fracao dos chamados com tom de insatisfacao',
  qtd_mencoes_ouvidoria BIGINT COMMENT 'Chamados que citaram ouvidoria, ANEEL, Procon ou processo',
  qtd_chamados_risco_saude BIGINT COMMENT 'Chamados com relato de risco a saude ou seguranca',
  qtd_urgencia_alta BIGINT COMMENT 'Chamados de urgencia alta',
  reincidente BOOLEAN COMMENT 'Teve 3 ou mais chamados dentro de 30 dias',
  motivo_predominante STRING COMMENT 'Motivo mais frequente',
  ultimo_equipamento_citado STRING COMMENT 'Equipamento de rede citado mais recentemente',
  ultima_fala STRING COMMENT 'Transcricao anonimizada do chamado mais recente',
  primeiro_chamado_em TIMESTAMP_NTZ COMMENT 'Primeiro chamado',
  ultimo_chamado_em TIMESTAMP_NTZ COMMENT 'Chamado mais recente',
  risco_ouvidoria STRING COMMENT 'alto se citou ouvidoria. medio se reincidente insatisfeito ou relatou risco a saude. baixo nos demais'
)
TBLPROPERTIES ('delta.feature.timestampNtz' = 'supported')
COMMENT 'Quais clientes estao em rota de reclamacao na ouvidoria?'
AS WITH chamados AS (
  SELECT *,
    count(*) OVER (PARTITION BY id_cliente ORDER BY abertura
                   RANGE BETWEEN INTERVAL 30 DAYS PRECEDING AND CURRENT ROW) AS chamados_em_30_dias
  FROM ${catalogo}.${schema_silver}.chamados_enriquecidos
),
por_cliente AS (
  SELECT
    id_cliente,
    max_by(id_conjunto, abertura)   AS id_conjunto,
    max_by(nome_conjunto, abertura) AS nome_conjunto,
    max_by(bairro, abertura)        AS bairro,
    count(*)                        AS qtd_chamados,
    count(DISTINCT id_uc)           AS qtd_ucs_com_chamado,
    count_if(sentimento = 'negative') AS qtd_chamados_negativos,
    count_if(sentimento = 'negative') / count(*) AS proporcao_negativa,
    count_if(ameacou_ouvidoria)     AS qtd_mencoes_ouvidoria,
    count_if(risco_a_saude)         AS qtd_chamados_risco_saude,
    count_if(urgencia = 'alta')     AS qtd_urgencia_alta,
    max(chamados_em_30_dias) >= 3   AS reincidente,
    mode(motivo, true)              AS motivo_predominante,
    max_by(equipamento_citado, CASE WHEN equipamento_citado IS NOT NULL THEN abertura END) AS ultimo_equipamento_citado,
    max_by(transcricao_anonimizada, abertura) AS ultima_fala,
    min(abertura)                   AS primeiro_chamado_em,
    max(abertura)                   AS ultimo_chamado_em
  FROM chamados
  GROUP BY id_cliente
)
SELECT *,
  CASE
    WHEN qtd_mencoes_ouvidoria > 0 THEN 'alto'
    WHEN (reincidente AND qtd_chamados_negativos > 0) OR qtd_chamados_risco_saude > 0 THEN 'medio'
    ELSE 'baixo'
  END AS risco_ouvidoria
FROM por_cliente;
