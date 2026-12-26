-- RN-06: dois eixos. RN-07: a saida e prioridade, nunca acusacao. RN-08: regra explicavel.
CREATE OR REFRESH MATERIALIZED VIEW ${catalogo}.${schema_gold}.prioridade_inspecao_uc (
  id_uc STRING COMMENT 'Unidade consumidora a visitar',
  id_conjunto STRING COMMENT 'Codigo do conjunto',
  nome_conjunto STRING COMMENT 'Nome do conjunto',
  bairro STRING COMMENT 'Bairro da unidade consumidora',
  classe_consumo STRING COMMENT 'Classe de consumo',
  prioridade_inspecao STRING COMMENT 'Prioridade de visita tecnica: alta, media ou baixa. Nao e conclusao sobre a causa',
  caiu_contra_si BOOLEAN COMMENT 'O consumo caiu alem do limiar contra o proprio baseline',
  vizinhanca_estavel BOOLEAN COMMENT 'O conjunto ficou dentro da faixa de estabilidade',
  atende_os_dois_eixos BOOLEAN COMMENT 'Caiu sozinha enquanto a vizinhanca se manteve',
  sinal_violacao_recente BOOLEAN COMMENT 'O medidor sinalizou violacao nos ultimos 30 dias',
  variacao_da_uc DOUBLE COMMENT 'Variacao do consumo medio da UC, fracao. -0.4 significa queda de 40 por cento',
  variacao_do_conjunto DOUBLE COMMENT 'Variacao do consumo medio do conjunto, fracao',
  consumo_medio_baseline_kwh DOUBLE COMMENT 'Consumo medio diario nos 90 dias anteriores',
  consumo_medio_recente_kwh DOUBLE COMMENT 'Consumo medio diario nos ultimos 30 dias',
  dias_no_baseline BIGINT COMMENT 'Dias com leitura valida no baseline',
  dias_no_periodo_recente BIGINT COMMENT 'Dias com leitura valida no periodo recente',
  motivo_observado STRING COMMENT 'O que foi visto no dado, para o inspetor'
)
COMMENT 'Quais unidades consumidoras merecem visita tecnica primeiro? A queda de consumo tambem pode ser mudanca de morador, imovel desocupado, defeito de medidor ou erro de leitura'
AS WITH eixos AS (
  SELECT *,
    coalesce(variacao_da_uc < -${limiar_queda_consumo}, false) AS caiu_contra_si,
    abs(variacao_do_conjunto) <= ${faixa_estabilidade_conjunto} AS vizinhanca_estavel
  FROM ${catalogo}.${schema_silver}.baseline_consumo
)
SELECT
  id_uc, id_conjunto, nome_conjunto, bairro, classe_consumo,
  CASE
    WHEN caiu_contra_si AND vizinhanca_estavel AND sinal_violacao_recente THEN 'alta'
    WHEN (caiu_contra_si AND vizinhanca_estavel) OR sinal_violacao_recente THEN 'media'
    ELSE 'baixa'
  END AS prioridade_inspecao,
  caiu_contra_si, vizinhanca_estavel,
  caiu_contra_si AND vizinhanca_estavel AS atende_os_dois_eixos,
  sinal_violacao_recente, variacao_da_uc, variacao_do_conjunto,
  consumo_medio_baseline_kwh, consumo_medio_recente_kwh, dias_no_baseline, dias_no_periodo_recente,
  CASE
    WHEN caiu_contra_si AND vizinhanca_estavel AND sinal_violacao_recente
      THEN 'Consumo caiu enquanto a vizinhanca se manteve e o medidor sinalizou violacao'
    WHEN caiu_contra_si AND vizinhanca_estavel THEN 'Consumo caiu enquanto a vizinhanca se manteve'
    WHEN sinal_violacao_recente THEN 'Medidor sinalizou violacao, sem queda individual de consumo'
    ELSE 'Consumo caiu junto com o conjunto, indicio de evento de rede'
  END AS motivo_observado
FROM eixos
WHERE caiu_contra_si OR sinal_violacao_recente;
