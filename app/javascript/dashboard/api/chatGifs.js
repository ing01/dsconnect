import ApiClient from './ApiClient';

// Banco de GIFs do Chat Interno. A busca passa pelo servidor (a chave do Giphy
// nao sai de la').
class ChatGifsAPI extends ApiClient {
  constructor() {
    super('chat_gifs', { accountScoped: true });
  }

  search({ query = '', offset = 0 } = {}) {
    return this.get({ q: query, offset });
  }
}

export default new ChatGifsAPI();
