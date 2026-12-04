# API de Integração — abrir o chamado do cliente e o ticket filho de Desenvolvimento

Como abrir pela API o mesmo par de chamados que a equipe abre hoje no DSConnect:

- o **pai** é o chamado do cliente, numa Mesa de atendimento (ex.: Especialistas);
- o **filho** é o ticket de Desenvolvimento, que nasce do pai pela aba **Desenvolvimento**
  do ticket.

A API faz o filho do mesmo jeito que a tela. Ele fica ligado ao pai, aparece na aba
Desenvolvimento do pai e fica registrado no Histórico dos dois.

- **Base:** `https://dsconnect.duesoft.com.br/api/v1/integrations`
- **Autenticação:** cabeçalho `X-Ticket-Api-Key: <chave>` em toda chamada.
- **Formato:** JSON (`Content-Type: application/json`), exceto o envio de arquivo.
- **Conta:** vem da chave. Id de outra conta ou inexistente responde `404`.

---

## 1. Antes de começar: os ids que a abertura usa

| O que | Chamada | Use no corpo |
|---|---|---|
| Mesas e Estágios | `GET /teams` | `team_id` e `ticket_column_id` |
| Categorias de cada Mesa | `GET /ticket_categories` | `ticket_category_id` (tem de ser da Mesa do ticket) |
| Empresas | `GET /companies` | `company_id` |
| Responsáveis | `GET /users` | `assignee_id` (tem de ser membro da Mesa) |
| Sprints | `GET /sprints` | `sprint_id` (da Mesa do ticket; sem ele, vai para o Backlog) |

Basta consultar uma vez e guardar: esses ids só mudam quando alguém altera a configuração
das Mesas.

---

## 2. Passo 1 — abrir o chamado pai (Mesa Especialistas)

`POST /tickets`

```json
{
  "ticket": {
    "title": "Agropet - Rejeição 539 ao emitir NF-e",
    "description": "Cliente não consegue emitir a nota. Rejeição 539 desde 03/12.",
    "priority": "high",
    "team_id": 12,
    "ticket_category_id": 87,
    "company_id": 587,
    "contact_id": 1204
  }
}
```

| Campo | Obrigatório | Observação |
|---|---|---|
| `title` | sim | |
| `description` | sim | |
| `priority` | sim | `low`, `medium`, `high` ou `urgent` |
| `ticket_category_id` | sim | Categoria **da Mesa** do ticket |
| `team_id` e/ou `ticket_column_id` | sim (um dos dois) | Só `team_id`: entra no primeiro Estágio da Mesa |
| `company_id` | não | Empresa do cliente |
| `contact_id` | não | Solicitante. Tem de ser um contato **da Empresa** informada |
| `assignee_id` | não | Responsável, membro da Mesa |
| `conversation_id` | não | Liga o chamado a uma conversa já existente |

Resposta `201` com o ticket completo. Guarde o **`id`**: ele é usado no passo 2. O
`display_id` é o número que aparece na tela (o "#37829").

---

## 3. Passo 2 — abrir o ticket filho de Desenvolvimento

`POST /tickets/{id do pai}/children`

É a mesma coisa que clicar em **Desenvolvimento > Criar** no ticket pai. O que não for
enviado é preenchido como a tela preenche:

| Campo | Se não vier |
|---|---|
| Mesa (`team_id`) | A **Mesa de Desenvolvimento** da conta |
| Estágio (`ticket_column_id`) | O primeiro Estágio da Mesa |
| Título (`title`) | O título do pai |
| Descrição (`description`) | A descrição do pai, em texto puro |
| Empresa e Solicitante | Os do pai |
| Prioridade (`priority`) | `medium` |
| Anexos do pai | Copiados para o filho (cada um com a própria cópia do arquivo) |

A **Categoria** (`ticket_category_id`) é obrigatória e precisa ser uma Categoria da Mesa de
Desenvolvimento, como na tela.

Exemplo mínimo, em que tudo vem do pai:

```json
{
  "ticket": { "ticket_category_id": 140 }
}
```

Exemplo completo:

```json
{
  "ticket": {
    "title": "Corrigir rejeição 539 na emissão de NF-e",
    "description": "Ao emitir com CFOP 5.405 o XML sai sem o grupo ICMS60.",
    "ticket_category_id": 140,
    "priority": "urgent",
    "assignee_id": 33,
    "development_type": "bug",
    "sprint_id": 9,
    "estimativa_original_horas": 2.5
  },
  "copy_attachments": true
}
```

Além dos campos acima, valem todos os campos de criação do `POST /tickets`: os campos do
card de desenvolvimento, `custom_attributes`, `observation` e `due_date`. Em
`development_type`, os valores aceitos são `bug`, `task` e `story`.

| Opção | Padrão | O que faz |
|---|---|---|
| `copy_attachments` | `true` | `false` não copia os anexos do pai |
| `ticket.team_id` | Mesa de Desenvolvimento | Abre o filho em outra Mesa |
| `ticket.ticket_column_id` | primeiro Estágio | Abre o filho em outro Estágio da Mesa |

Resposta `201` com o filho completo. Nela, `parent_ticket_id` traz o id do pai. O pai passa
a listar o filho em `child_tickets`.

---

## 4. Anexos novos

Arquivo enviado depois da abertura:

`POST /tickets/{id}/attachments`, em `multipart/form-data`, com o campo `file`.

Na tela, um arquivo novo anexado ao abrir o filho vai para o filho e também para o pai.
Para ter o mesmo resultado pela API, envie o arquivo para os dois ids. Os anexos que já
estavam no pai são copiados pelo passo 2.

---

## 5. Vincular, listar e desvincular filhos

O mesmo que **Desenvolvimento > Vincular** e o botão de desvincular da aba:

| Ação | Chamada | Resposta |
|---|---|---|
| Listar os filhos | `GET /tickets/{id do pai}/children` | `200`, `{ "meta": {...}, "payload": [...] }` |
| Vincular um ticket que já existe | `PUT /tickets/{id do pai}/children/{id do filho}` | `200` com o filho |
| Desvincular | `DELETE /tickets/{id do pai}/children/{id do filho}` | `204`. O ticket continua existindo, só perde o pai |

Vincular de novo um filho que já é desse pai não muda nada e responde `200`.

---

## 6. Erros

| Código | Quando |
|---|---|
| `401` | Chave ausente ou inválida |
| `404` | Pai, filho, Mesa, Categoria, Empresa ou usuário inexistente ou de outra conta. Também no `DELETE` de um ticket que não é filho desse pai |
| `422` | Regra de abertura violada. Exemplos: Categoria faltando ou de outra Mesa; responsável fora da Mesa; Solicitante que não é da Empresa; Estágio de outra Mesa; ticket ligado a ele mesmo ou a um descendente. O corpo traz `message` e, quando dá para apontar, o campo em `attributes` |
| `422` com `attributes: ["team_id"]` | A conta não tem Mesa de Desenvolvimento: envie `team_id` |
| `429` | Limite de chamadas da chave excedido |

---

## 7. Resumo do fluxo

```
1. POST /tickets                          -> pai na Mesa Especialistas        (guarda o id)
2. POST /tickets/{pai}/children           -> filho na Mesa de Desenvolvimento (só a Categoria é obrigatória)
3. POST /tickets/{filho}/attachments      -> arquivos novos (e no pai, se quiser igual à tela)
4. GET  /tickets/{pai}                    -> confere: child_tickets traz o filho
```
