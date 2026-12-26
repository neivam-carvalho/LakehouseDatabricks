-- Extracao por REGRA DE TEXTO, nao por modelo. O que ela nao pega:
--   * ironia e negacao: "que otimo, mais um dia sem luz" pode sair com o sentimento errado
--   * sinonimo fora da lista: "tudo apagado" casa, "fiquei no breu" nao
--   * motivo composto: falta de energia E conta alta recebe um rotulo so
--   * nome dito diferente da coluna (apelido, so o primeiro nome): passa identificado (risco de LGPD)
--
-- A origem e o arquivo do volume, e nao bronze.chamados: a bronze tem column mask (RN-10) e o
-- pipeline, que roda como um usuario fora do grupo de atendimento, leria [RESTRITO] no lugar do texto.

-- RN-09: nome primeiro (nao tem formato, vem da coluna do proprio registro), depois CPF e telefone.
CREATE OR REFRESH MATERIALIZED VIEW ${catalogo}.${schema_silver}.chamados_anonimizados
TBLPROPERTIES ('delta.feature.timestampNtz' = 'supported')
AS SELECT
  c.id_chamado, c.id_uc, u.id_cliente, u.id_conjunto, u.nome_conjunto, u.bairro, u.classe_consumo,
  c.abertura,
  to_date(c.abertura) AS data_chamado,
  hour(c.abertura)    AS hora_chamado,
  c.canal, c.duracao_segundos,
  regexp_replace(
    regexp_replace(
      replace(c.transcricao, c.nome_solicitante, '[MASCARADO]'),
      '[0-9]{3}[.][0-9]{3}[.][0-9]{3}-[0-9]{2}', '[MASCARADO]'),
    '[(][0-9]{2}[)] *9?[0-9]{4}-?[0-9]{4}', '[MASCARADO]') AS transcricao_anonimizada,
  'regras_de_texto' AS anonimizado_por,
  c.origem, c.ingerido_em
FROM read_files('${volume_landing}/chamados/', format => 'parquet') c
LEFT JOIN ${catalogo}.${schema_silver}.unidades_consumidoras u USING (id_uc);

-- Le somente o texto ja anonimizado. A ordem do CASE de motivo e regra de negocio: o primeiro vence.
CREATE OR REFRESH MATERIALIZED VIEW ${catalogo}.${schema_silver}.chamados_enriquecidos
TBLPROPERTIES ('delta.feature.timestampNtz' = 'supported')
AS SELECT
  *,
  CASE
    WHEN transcricao_anonimizada RLIKE '(?i)absurdo|abuso|ninguem|sem energia|queimou|perdi|terceira vez|faisca|ouvidoria|dobro|apagou|escuro|nao bate|nao e normal|risco|subiu tanto' THEN 'negative'
    WHEN transcricao_anonimizada RLIKE '(?i)agradecer|resolveram|parabens' THEN 'positive'
    ELSE 'neutral'
  END AS sentimento,
  CASE
    -- risco a saude vem ANTES de religacao comum: e a mesma frase com uma pessoa em risco no meio
    WHEN transcricao_anonimizada RLIKE '(?i)dialise|oxigenio|remedio na geladeira|crianca pequena' THEN 'religacao_urgente'
    WHEN transcricao_anonimizada RLIKE '(?i)escuro|sem energia|apagou|falta de energia|sem luz|cai a luz|retorno da energia' THEN 'falta_energia'
    WHEN transcricao_anonimizada RLIKE '(?i)piscando|oscila|queimou|tensao aqui|lampada apaga' THEN 'oscilacao_tensao'
    WHEN transcricao_anonimizada RLIKE '(?i)releitura|estimativa|nao bate' THEN 'erro_leitura'
    WHEN transcricao_anonimizada RLIKE '(?i)conta veio|dobro|fatura subiu|trezentos reais|revisar essa conta' THEN 'fatura_alta'
    WHEN transcricao_anonimizada RLIKE '(?i)poste|galho|lampada do .* rua|inclinado|faisca' THEN 'poste_avariado'
    WHEN transcricao_anonimizada RLIKE '(?i)religacao|religar|paguei' THEN 'religacao'
    ELSE 'duvida_cadastral'
  END AS motivo,
  nullif(regexp_extract(transcricao_anonimizada,
    '(?i)(alimentador|chave fusivel|ramal de ligacao|rede de baixa tensao|religador|transformador|disjuntor|medidor|cabo de entrada|poste)', 1), '') AS equipamento_citado,
  transcricao_anonimizada RLIKE '(?i)oxigenio|dialise|remedio|crianca|hospital|faisca|incendio|idoso' AS risco_a_saude,
  CASE
    WHEN transcricao_anonimizada RLIKE '(?i)oxigenio|dialise|remedio|crianca|hospital|faisca|incendio|idoso' THEN 'alta'
    WHEN transcricao_anonimizada RLIKE '(?i)escuro|sem energia|apagou|falta de energia|sem luz|cai a luz|retorno da energia|religacao urgente|poste|galho|inclinado' THEN 'media'
    ELSE 'baixa'
  END AS urgencia,
  transcricao_anonimizada RLIKE '(?i)ouvidoria|aneel|procon|processo' AS ameacou_ouvidoria,
  'regras_de_texto' AS enriquecido_por
FROM ${catalogo}.${schema_silver}.chamados_anonimizados;
