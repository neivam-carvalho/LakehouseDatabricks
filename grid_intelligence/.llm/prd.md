# Grid Intelligence — PRD

Plataforma de dados e IA da **Luz do Vale Distribuidora S.A.** (ficticia), no Databricks.
Todos os prompts da sequencia consultam este documento.

## 1. Dominio

Distribuidora de energia eletrica regulada pela ANEEL, com tres dores medidas em dinheiro:

1. **Continuidade do fornecimento.** Interromper alem do limite regulatorio gera compensacao
   automatica ao consumidor (mais de R$ 1,1 bilhao pago no Brasil em 2024).
2. **Perdas nao tecnicas.** Energia distribuida e nao faturada (cerca de R$ 11,5 bilhoes em
   2025, dos quais R$ 7,9 bilhoes repassados a tarifa).
3. **Atendimento ao cliente.** Transcricoes que ninguem le trazem o aviso antecipado da
   reclamacao na ouvidoria.

## 2. Glossario — usar estes termos, sem sinonimo aproximado

| Termo | Definicao |
|---|---|
| **UC — Unidade Consumidora** | Ponto de entrega de energia. **Nao e sinonimo de cliente**: um cliente pode ter varias UCs |
| **Conjunto** | Subdivisao geografica da area de concessao. Unidade de agregacao do regulador |
| **DEC** | Duracao Equivalente de Interrupcao por UC — tempo medio, em horas, sem fornecimento |
| **FEC** | Frequencia Equivalente de Interrupcao por UC — numero medio de interrupcoes |
| **PNT** | Perdas Nao Tecnicas |
| **Prioridade de inspecao** | Classificacao de quanto uma UC merece visita tecnica |

## 3. Regras de negocio

- **RN-01** — So interrupcoes com **3 minutos ou mais** entram na apuracao de DEC e FEC. A
  regra vive na transformacao, nunca no relatorio. O limiar vem de configuracao.
- **RN-02** — DEC = soma de (duracao em horas x UCs afetadas) / **total de UCs do conjunto**.
- **RN-03** — FEC = soma de UCs afetadas / **total de UCs do conjunto**.
- **RN-04** — DEC e FEC tem **uma unica definicao** no sistema, consumida por dashboard,
  agente e relatorio.
- **RN-05** — A apuracao e **mensal, por conjunto**.
- **RN-06** — Uma UC e candidata a inspecao quando o consumo cai em **dois eixos
  simultaneos**: contra o proprio baseline **e** enquanto a vizinhanca permanece estavel.
- **RN-07** — A saida da deteccao e **prioridade de inspecao** (alta, media, baixa),
  **nunca** rotulo de fraude, furto ou culpa. Nenhuma coluna, variavel ou comentario do
  projeto usa essas palavras como rotulo de saida.
- **RN-08** — A priorizacao e **regra explicavel**, nao modelo treinado: cada UC da lista
  tem de ser reconstruivel linha a linha.
- **RN-09** — Dado pessoal em transcricao e **mascarado antes** de qualquer analise de
  conteudo.
- **RN-10** — O texto original identificado e preservado com **acesso restrito**.
- **RN-11** — A ingestao **nao filtra, nao corrige e nao aplica regra de negocio**.
- **RN-12** — Todo registro ingerido carrega origem e momento de ingestao.
- **RN-13** — O agente conversacional acessa **apenas a camada de negocio** (gold).
- **RN-14** — Entidades da **gold** carregam descricao em linguagem de negocio. Bronze e
  silver nao precisam.

> RN-02, RN-05 e RN-08 foram extraidas dos prompts 02 e 04. **RN-03 foi inferida** da formula
> do FEC (prompt 04): nenhum prompt a cita pelo numero.

## 4. Modelo de informacao

Camadas: `raw` (volume `landing`) → `bronze` → `silver` → `gold`, um schema por camada, sem
prefixo de camada no nome das tabelas. `dev` e `prod` se isolam **pelo catalogo**.

| Base | Grao | Volume |
|---|---|---|
| `unidades_consumidoras` | uma por ponto de entrega | 4.000 (6 conjuntos) |
| `interrupcoes` | uma por evento de rede | 1.383 |
| `consumo_diario` | uma por UC por dia | ~5,85 milhoes (4 anos) |
| `chamados` | uma por ligacao, com transcricao | 2.801 |

Relacoes: cliente 1—N UC; conjunto 1—N UC; consumo e chamados se ligam a UC; interrupcao se
liga ao conjunto.

O dataset tem crescimento de 30% ao ano na carga, sazonalidade de verao no atendimento e
**defeitos propositais** (consumo nulo, negativo, impossivel, duplicatas e interrupcoes
abaixo de 3 minutos).

## 5. Entregas de negocio (gold)

| Tabela | Grao | Pergunta |
|---|---|---|
| `continuidade_conjunto_mes` | conjunto x mes | Estamos dentro do limite regulatorio? |
| `prioridade_inspecao_uc` | UC candidata | Quais UCs visitar primeiro? |
| `saude_cliente` | cliente | Quem esta em rota de reclamacao na ouvidoria? |
| `painel_operacional_dia` | conjunto x dia | O que precisa de acao hoje? |

A definicao de DEC e FEC vive na metric view `continuidade_metricas`.

## 6. Diretriz de simplicidade (todos os prompts)

Codigo para ser lido ao vivo, em aula.

- Sem expectations e sem `CONSTRAINT`: regra de negocio vira `WHERE`.
- Sem `COMMENT` em bronze e silver. So gold e metric view levam descricao.
- Sem `TBLPROPERTIES`, `CLUSTER BY` e afins, a menos que sem eles quebre.
- Sem tratamento de caso que o dataset nao tem.
- `SELECT` direto em vez de varias CTEs. Comentario so onde a decisao nao e obvia.
- Validacao extra: **nao acrescentar**; sugerir em uma linha e deixar o usuario decidir.

## 7. Convencoes

- Portugues do Brasil; nomes de entidades, colunas e arquivos sem acentuacao.
- Nenhum catalogo fixado em codigo: `${var.catalog}`; schema: `${resources.schemas.<camada>.name}`.
- Nenhum modelo de IA fixado em codigo: usar as funcoes `ai_*`.
- Perfil da CLI: `grid_intelligence`.
