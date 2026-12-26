-- RN-10: o texto identificado fica na bronze, visivel so para o grupo de atendimento.
-- LIMITACAO: bronze.chamados e do pipeline, e um full refresh recria a tabela e derruba a mascara.
-- Por isso esta task roda depois do pipeline, a cada execucao do job. Rodar o pipeline avulso
-- com full refresh deixa a tabela sem mascara ate o proximo job.
-- O arquivo original no volume raw.landing nao e mascarado: o acesso a ele e pelo grant do volume.
USE CATALOG IDENTIFIER(:catalogo);
USE SCHEMA IDENTIFIER(:schema_bronze);

CREATE OR REPLACE FUNCTION mascarar_atendimento(valor STRING)
RETURNS STRING
RETURN CASE WHEN is_account_group_member('atendimento') THEN valor ELSE '[RESTRITO]' END;

ALTER TABLE chamados ALTER COLUMN nome_solicitante SET MASK mascarar_atendimento;
ALTER TABLE chamados ALTER COLUMN telefone_solicitante SET MASK mascarar_atendimento;
ALTER TABLE chamados ALTER COLUMN transcricao SET MASK mascarar_atendimento;
