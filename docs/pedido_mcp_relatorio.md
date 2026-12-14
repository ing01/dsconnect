# Pedido ao Atendente: avisar quando a IA não entendeu o cliente

O DSConnect passou a ter o relatório **Atendimentos da IA**: conversas resolvidas pela IA, repassadas ao suporte e aquelas em que ela não entendeu o cliente. O motivo do repasse (`handoff.reason`) já chega e aparece no relatório.

Falta um sinal para "não entendi". Pedimos um campo na resposta de `POST /v1/dsconnect/messages`:

```json
{
  "reply": "Pode me contar por texto o que está acontecendo?",
  "meta": { "understood": false }
}
```

| Campo | Quando enviar | Conteúdo |
|---|---|---|
| `meta.understood` | Sempre que a IA responder | `false` quando ela não entendeu o pedido, o contexto, o áudio ou a imagem; `true` nos demais casos |

O campo é opcional para o DSConnect: sem ele nada quebra. Nesse caso, o relatório usa apenas `meta.guardrail` e frases como "não entendi" ou "não consigo ouvir" na resposta, o que deixa casos de fora.
