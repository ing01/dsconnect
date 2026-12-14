/* global axios */

import ApiClient from './ApiClient';

// Ficha do atendimento de uma conversa (resumo feito pela IA).
class AttendanceRecordsAPI extends ApiClient {
  constructor() {
    super('conversations', { accountScoped: true });
  }

  get(conversationId) {
    return axios.get(`${this.url}/${conversationId}/attendance_record`);
  }

  generate(conversationId) {
    return axios.post(`${this.url}/${conversationId}/attendance_record`);
  }
}

export default new AttendanceRecordsAPI();
