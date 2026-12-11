/* global axios */
import ApiClient from './ApiClient';

class AgentBotsAPI extends ApiClient {
  constructor() {
    super('agent_bots', { accountScoped: true });
  }

  create(data) {
    return axios.post(this.url, data, {
      headers: { 'Content-Type': 'multipart/form-data' },
    });
  }

  update(id, data) {
    return axios.patch(`${this.url}/${id}`, data, {
      headers: { 'Content-Type': 'multipart/form-data' },
    });
  }

  deleteAgentBotAvatar(botId) {
    return axios.delete(`${this.url}/${botId}/avatar`);
  }

  resetAccessToken(botId) {
    return axios.post(`${this.url}/${botId}/reset_access_token`);
  }

  resetSecret(botId) {
    return axios.post(`${this.url}/${botId}/reset_secret`);
  }

  // Teste do Agente de atendimento: nada e' gravado no DSConnect. Com imagem,
  // vai como multipart (o arquivo junto); o servidor apaga a imagem depois.
  playground(botId, { sessionId, companyId, text, history, image }) {
    if (image) {
      const form = new FormData();
      form.append('session_id', sessionId);
      if (companyId) form.append('company_id', companyId);
      form.append('text', text);
      history.forEach(item => {
        form.append('history[][role]', item.role);
        form.append('history[][text]', item.text);
      });
      form.append('image', image);
      return axios.post(`${this.url}/${botId}/playground`, form);
    }
    return axios.post(`${this.url}/${botId}/playground`, {
      session_id: sessionId,
      company_id: companyId || undefined,
      text,
      history,
    });
  }

  // O teste roda em segundo plano: `playground` devolve um request_id e o
  // resultado vem daqui ({ status: pending|done|error, data?, error? }).
  playgroundResult(botId, requestId) {
    return axios.get(`${this.url}/${botId}/playground_result`, {
      params: { request_id: requestId },
    });
  }

  playgroundReset(botId, sessionId) {
    return axios.post(`${this.url}/${botId}/playground_reset`, {
      session_id: sessionId,
    });
  }
}

export default new AgentBotsAPI();
