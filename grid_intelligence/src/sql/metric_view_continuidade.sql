-- A UNICA definicao de DEC e FEC do projeto (RN-02, RN-03, RN-04).
-- Armadilhas:
--   1. O corpo entre $$ nao recebe parametro: catalogo e schema vem do USE abaixo.
--   2. Nenhum ponto e virgula dentro do bloco $$, nem em comment: o executor corta a instrucao nele.
--   3. Em varios meses o total de UCs se repete: a divisao direta e a media mensal. O acumulado
--      divide a base pelo numero de meses.
USE CATALOG IDENTIFIER(:catalogo);
USE SCHEMA IDENTIFIER(:schema_gold);

CREATE OR REPLACE VIEW continuidade_metricas
WITH METRICS
LANGUAGE YAML
AS $$
version: 1.1
source: continuidade_conjunto_mes
comment: "Continuidade do fornecimento por conjunto e mes. Unica definicao de DEC e FEC"

dimensions:
  - name: Conjunto
    expr: nome_conjunto
    comment: "Nome do conjunto, subdivisao geografica usada pelo regulador"
    synonyms: ["regiao", "area", "conjunto eletrico"]
  - name: Codigo do Conjunto
    expr: id_conjunto
    comment: "Codigo do conjunto"
  - name: Municipio
    expr: municipio
    comment: "Municipio do conjunto"
    synonyms: ["cidade"]
  - name: Mes
    expr: mes_apuracao
    comment: "Mes de apuracao, sempre no dia 1"
    synonyms: ["mes de apuracao", "periodo"]

measures:
  - name: DEC
    expr: SUM(uc_horas_interrompidas) / SUM(total_ucs)
    comment: "Duracao media mensal de interrupcao por unidade consumidora, em horas"
    synonyms: ["quantas horas sem luz", "duracao das interrupcoes"]
    format: {type: number, decimal_places: {type: exact, places: 2}}
  - name: FEC
    expr: SUM(uc_interrupcoes) / SUM(total_ucs)
    comment: "Numero medio mensal de interrupcoes por unidade consumidora"
    synonyms: ["quantas vezes faltou luz", "frequencia de interrupcoes"]
    format: {type: number, decimal_places: {type: exact, places: 2}}
  - name: DEC Acumulado
    expr: SUM(uc_horas_interrompidas) / (SUM(total_ucs) / COUNT(DISTINCT mes_apuracao))
    comment: "Horas sem fornecimento por unidade consumidora somadas no periodo inteiro"
    synonyms: ["DEC do periodo", "DEC anual"]
    format: {type: number, decimal_places: {type: exact, places: 2}}
  - name: Interrupcoes
    expr: SUM(qtd_interrupcoes)
    comment: "Quantidade de interrupcoes de 3 minutos ou mais"
    synonyms: ["eventos", "quedas de energia"]
    format: {type: number, decimal_places: {type: exact, places: 0}}
  - name: Interrupcoes Climaticas
    expr: SUM(qtd_interrupcoes_climaticas)
    comment: "Interrupcoes causadas por clima"
    format: {type: number, decimal_places: {type: exact, places: 0}}
  - name: Proporcao Climatica
    expr: SUM(qtd_interrupcoes_climaticas) / NULLIF(SUM(qtd_interrupcoes), 0)
    comment: "Fracao das interrupcoes causada por clima"
    format: {type: percentage, decimal_places: {type: exact, places: 1}}
  - name: Interrupcoes Programadas
    expr: SUM(qtd_interrupcoes_programadas)
    comment: "Interrupcoes com aviso previo"
    format: {type: number, decimal_places: {type: exact, places: 0}}
  - name: Horas UC Interrompidas
    expr: SUM(uc_horas_interrompidas)
    comment: "Horas sem fornecimento somadas sobre todas as unidades afetadas"
    format: {type: number, decimal_places: {type: exact, places: 1}}
  - name: Maior Interrupcao
    expr: MAX(maior_duracao_horas)
    comment: "Duracao em horas do pior evento"
    format: {type: number, decimal_places: {type: exact, places: 2}}
  - name: Total de UCs
    expr: SUM(total_ucs) / COUNT(DISTINCT mes_apuracao)
    comment: "Unidades consumidoras atendidas"
    synonyms: ["base de clientes", "quantidade de unidades"]
    format: {type: number, decimal_places: {type: exact, places: 0}}
$$;
