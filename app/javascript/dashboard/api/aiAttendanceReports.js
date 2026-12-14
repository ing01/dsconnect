/* global axios */

import ApiClient from './ApiClient';

// Atendimentos da IA: o que o Agente de atendimento resolveu, repassou ou não
// entendeu. O arquivo (Excel ou PDF) vem pronto do servidor, com os mesmos filtros.
class AiAttendanceReportsAPI extends ApiClient {
  constructor() {
    super('ai_attendance_reports', { accountScoped: true });
  }

  fetch(params = {}) {
    return axios.get(this.url, { params });
  }

  // A conversa inteira, pelo número dela.
  conversation(displayId) {
    return axios.get(`${this.url}/${displayId}`);
  }

  exportFile(format, params = {}) {
    return axios.get(`${this.url}/export`, {
      params: { ...params, format_type: format },
      responseType: 'blob',
    });
  }
}

export default new AiAttendanceReportsAPI();
