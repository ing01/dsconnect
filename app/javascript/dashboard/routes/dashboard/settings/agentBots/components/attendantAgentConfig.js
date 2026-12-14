// Agente de atendimento: o bot que o DSConnect chama a cada mensagem do cliente.
// O endereco vai em `outgoing_url`, o token em `auth_token` (nunca volta da API) e o
// resto em `bot_config`.

export const needsUrl = botType => ['webhook', 'attendant'].includes(botType);

// O agente roda na rede interna do servidor (ex.: http://dsconnect-atendimento:3340):
// o nome do host nao tem ponto, entao a validacao de URL comum o recusaria.
export const isAgentUrl = value => {
  try {
    const parsed = new URL(String(value).trim());
    return ['http:', 'https:'].includes(parsed.protocol) && !!parsed.hostname;
  } catch {
    return false;
  }
};

const asId = value => (value ? Number(value) : null);

// Os campos do formulario a partir do bot salvo (ou vazios, para um bot novo).
export const attendantConfigFromBot = (bot = {}) => {
  const config = bot.bot_config || {};
  return {
    authToken: '',
    authTokenConfigured: Boolean(bot.auth_token_configured),
    timeoutSeconds: config.timeout_seconds
      ? String(config.timeout_seconds)
      : '',
    defaultQueueId: asId(config.default_queue_id),
    holdingQueueId: asId(config.holding_queue_id),
    ticketTeamId: asId(config.ticket_team_id),
    ticketColumnId: asId(config.ticket_column_id),
    handoffColumnId: asId(config.handoff_column_id),
  };
};

// O que vai para a API. So' o Agente de atendimento manda `bot_config`; o token so'
// quando foi digitado (em branco na edicao = manter o atual).
export const attendantPayload = form => {
  if (form.botType !== 'attendant') return {};

  const timeout = parseInt(form.timeoutSeconds, 10);
  const payload = {
    bot_config: {
      timeout_seconds: Number.isNaN(timeout) ? null : timeout,
      default_queue_id: asId(form.defaultQueueId),
      holding_queue_id: asId(form.holdingQueueId),
      ticket_team_id: asId(form.ticketTeamId),
      ticket_column_id: form.ticketTeamId ? asId(form.ticketColumnId) : null,
      handoff_column_id: form.ticketTeamId ? asId(form.handoffColumnId) : null,
    },
  };
  const token = (form.authToken || '').trim();
  if (token) payload.auth_token = token;
  return payload;
};
