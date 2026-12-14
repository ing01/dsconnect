# Pedido ao Atendente (MCP): devolver prioridade e complexidade

O DSConnect passa a gravar a **prioridade** e a **complexidade** que a IA analisar, na conversa e no chamado, e a mover o chamado de estágio. O Atendente só precisa **analisar e devolver** os dois valores. Não é preciso chamar nenhuma API do DSConnect para isso, nem ter token novo.

## 1. O que muda na regra atual

Hoje o contrato (§ sobre os campos de `ticket`) diz que `priority` é a prioridade padrão da empresa, lida do DueRules, e que "a IA não escolhe".

**Passa a ser:** a IA analisa o problema do cliente e escolhe a prioridade e a complexidade. A prioridade padrão da empresa pode entrar na análise como referência.

O que **não** muda: a IA continua sem falar de prioridade ou complexidade com o cliente. Os valores são internos.

## 2. O que o DSConnect envia

Cada `POST /v1/dsconnect/messages` passa a trazer, em `metadata.complexities`, as complexidades disponíveis:

```json
{
  "chatId": "8812",
  "text": "o caixa travou e não consigo vender",
  "metadata": {
    "complexities": [
      { "id": 1, "name": "Baixa" },
      { "id": 2, "name": "Média" },
      { "id": 3, "name": "Alta" }
    ]
  }
}
```

Os IDs e nomes acima são só exemplo. Use sempre a lista recebida, porque ela é configurável no DSConnect.

Hoje `metadata` é "aceito e ignorado" pelo Atendente. Ele precisa passar a ler `metadata.complexities` e entregar essa lista ao modelo. Se a lista vier vazia ou não vier, devolva só a prioridade.

## 3. O que o Atendente deve devolver

Um campo novo, `classification`, no primeiro nível da resposta:

```json
{
  "reply": "Vou passar para o suporte.",
  "handoff": { "required": true, "queue": "suporte", "reason": "Caixa travado, loja sem vender" },
  "classification": { "priority": "urgent", "complexityId": 2 }
}
```

| Campo | Valores | Observação |
|---|---|---|
| `classification.priority` | `low`, `medium`, `high`, `urgent` | `baixa`, `media`, `alta` e `urgente` também são aceitos |
| `classification.complexityId` | um `id` de `metadata.complexities` | número; ID fora da lista é ignorado |

Regras:

- **Quando mandar:** em toda resposta em que já houver informação para classificar. A análise pode mudar durante a conversa; vale a última enviada.
- **No repasse:** a resposta com `handoff.required: true` deve sempre trazer `classification`. É o que o suporte vai ver.
- **Sem certeza:** não mande o campo. O DSConnect não assume valor padrão.
- **Chamado:** continua como hoje (`actions[type=ticket]`). O `classification` vale para o chamado aberto pela IA por API (`created`) e para o que o DSConnect abre (`pending`), e prevalece sobre o `ticket.priority`.

## 4. O que o DSConnect faz com isso

Só enquanto a conversa está com o Atendente. O que um atendente humano ajustar depois não é sobrescrito.

| Momento | DSConnect |
|---|---|
| Resposta com `classification` | Grava a prioridade na conversa; prioridade e complexidade no chamado aberto do atendimento |
| `handoff.required: true` | Grava a classificação, move o chamado para o estágio de fila e passa a conversa para a fila |
| Atendente assume a conversa | Move o chamado para "Em atendimento" e define o responsável |

Os estágios são responsabilidade do DSConnect: o Atendente não precisa informar nem conhecer os IDs.

## 5. Como validar

Depois que as duas partes estiverem publicadas, numa caixa de teste com a IA ligada:

1. Descreva um problema grave (ex.: "o caixa travou e não consigo vender"). A conversa deve ficar com prioridade alta ou urgente.
2. Peça um atendente. O chamado deve ir para o estágio de fila com prioridade e complexidade preenchidas.
3. Assuma a conversa. O chamado deve ir para "Em atendimento".

O ícone de teste do robô no DSConnect (Testar o agente) ainda não mostra o `classification`; use uma conversa de verdade ou o painel do Atendente para conferir a resposta.
