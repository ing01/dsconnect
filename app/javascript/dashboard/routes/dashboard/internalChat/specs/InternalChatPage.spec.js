import { mount, flushPromises } from '@vue/test-utils';
import { createStore } from 'vuex';
import InternalChatPage from '../pages/InternalChatPage.vue';
import internalChat from 'dashboard/store/modules/internalChat';
import InternalChatAPI from 'dashboard/api/internalChat';
import TicketsAPI from 'dashboard/api/tickets';
import { emitter } from 'shared/helpers/mitt';

vi.mock('dashboard/api/tickets', () => ({ default: { get: vi.fn() } }));

const { holder } = vi.hoisted(() => ({
  holder: { push: null, replace: null, query: {} },
}));

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

vi.mock('vue-router', () => ({
  useRouter: () => ({ push: holder.push, replace: holder.replace }),
  useRoute: () => ({ params: { accountId: 1 }, query: holder.query }),
}));

// Nenhuma chamada de rede nos testes. O cliente e um Proxy em vez de uma lista de
// metodos escrita a mao: a lista envelhece, e um metodo novo no cliente real
// derruba o teste com "is not a function" - foi o que aconteceu quando o Chat
// ganhou mensagens fixadas, e eram 42 rejeicoes nao tratadas escondendo qualquer
// erro de verdade. Cada metodo responde vazio por padrao; quem precisa de
// resposta a define no exemplo.
vi.mock('dashboard/api/internalChat', () => {
  const metodos = new Map();
  const cliente = new Proxy(
    {},
    {
      get: (_alvo, nome) => {
        if (!metodos.has(nome)) {
          metodos.set(
            nome,
            vi.fn(() => Promise.resolve({ data: { payload: [] } }))
          );
        }
        return metodos.get(nome);
      },
    }
  );
  return { default: cliente };
});

const AGENTS = [
  {
    id: 11,
    name: 'João Vitor',
    role: 'administrator',
    availability_status: 'online',
    confirmed: true,
  },
  {
    id: 12,
    name: 'Maria Silva',
    role: 'agent',
    availability_status: 'online',
    confirmed: true,
  },
  {
    id: 13,
    name: 'Carla Reis',
    role: 'agent',
    availability_status: 'busy',
    confirmed: true,
  },
];

const ROOMS = [
  {
    id: 5,
    kind: 'direct',
    name: null,
    userId: 12,
    memberIds: [11, 12],
    unread: 2,
  },
  {
    id: 7,
    kind: 'channel',
    name: 'suporte',
    description: 'Canal da equipe de suporte',
    memberIds: [11, 12, 13],
    unread: 0,
  },
];

const MESSAGES = [
  {
    id: 101,
    userId: 12,
    body: 'Conseguiu verificar o #32516?',
    createdAt: 1787000000,
    reactions: [],
    replyTo: null,
  },
  {
    id: 102,
    userId: 11,
    body: 'Estou olhando agora.',
    createdAt: 1787000100,
    reactions: [],
    replyTo: null,
  },
];

// O estado sai do PROPRIO modulo, clonado para cada exemplo ter o seu.
//
// Antes cada spec reescrevia a forma do estado a mao, e ela envelhecia sozinha:
// bastou o modulo ganhar `pinnedMessages` para os getters lerem `undefined` e a
// tela inteira falhar no render - o componente estava certo, os specs e que
// descreviam um estado que ja nao existia.
const freshState = () => structuredClone(internalChat.state);

// `slowRooms`: a lista de salas ja esta no store (o menu lateral a carrega), mas a
// resposta que a tela do Chat espera so chega quando o exemplo mandar - como na
// vida real, com a lista a vista e a tela ainda carregando.
const mountPage = async ({ slowRooms = false, query = {} } = {}) => {
  holder.push = vi.fn();
  holder.replace = vi.fn();
  holder.query = query;

  let resolveRooms;
  if (slowRooms) {
    InternalChatAPI.get.mockReturnValue(
      new Promise(resolve => {
        resolveRooms = () => resolve({ data: { payload: ROOMS } });
      })
    );
  } else {
    InternalChatAPI.get.mockResolvedValue({ data: { payload: ROOMS } });
  }
  InternalChatAPI.getMessages.mockResolvedValue({
    data: { payload: MESSAGES },
  });
  InternalChatAPI.markRead.mockResolvedValue({});

  const store = createStore({
    modules: { internalChat: { ...internalChat, state: freshState() } },
    getters: {
      getCurrentUser: () => AGENTS[0],
      // A tela le o papel para decidir se oferece apagar mensagem alheia.
      getCurrentRole: () => 'agent',
      'agents/getVerifiedAgents': () => AGENTS,
    },
    actions: { 'agents/get': () => Promise.resolve() },
  });

  const wrapper = mount(InternalChatPage, {
    global: {
      plugins: [store],
      stubs: {
        Avatar: { props: ['name'], template: '<span>{{ name }}</span>' },
        Icon: true,
        Dialog: {
          template: '<div><slot /></div>',
          methods: { open() {}, close() {} },
        },
        Button: { template: '<button />' },
        OnClickOutside: { template: '<div><slot /></div>' },
      },
    },
  });

  if (slowRooms) {
    store.commit('internalChat/SET_INTERNAL_CHAT_ROOMS', ROOMS);
    await flushPromises();
    return { wrapper, store, resolveRooms };
  }

  // Duas idas ao servidor antes da tela ficar pronta - as salas e depois o
  // histórico da primeira -, então uma rodada de promessas não basta.
  await flushPromises();
  await flushPromises();
  return { wrapper, store };
};

describe('InternalChatPage', () => {
  beforeEach(() => vi.clearAllMocks());

  // O nome de quem criou o ticket leva ao Chat com `?user=`: abre a conversa direta.
  describe('opening a direct chat by ?user=', () => {
    it('opens the direct conversation with that person and keeps it on reload', async () => {
      InternalChatAPI.openDirect.mockResolvedValue({
        data: {
          id: 9,
          kind: 'direct',
          name: null,
          userId: 13,
          memberIds: [11, 13],
          unread: 0,
        },
      });

      await mountPage({ query: { user: '13' } });

      expect(InternalChatAPI.openDirect).toHaveBeenCalledWith(13);
      expect(InternalChatAPI.getMessages).toHaveBeenCalledWith(9);
      expect(holder.replace).toHaveBeenCalledWith({ query: { room: 9 } });
    });

    it('falls back to the usual first conversation when the person cannot be opened', async () => {
      InternalChatAPI.openDirect.mockRejectedValue(new Error('nao'));

      await mountPage({ query: { user: '13' } });

      // A URL passa a dizer a conversa que ficou a vista, e nao a pessoa que
      // nao abriu.
      expect(holder.replace).toHaveBeenCalledWith({ query: { room: 5 } });
      expect(InternalChatAPI.getMessages).toHaveBeenCalledWith(5);
    });

    it('ignores the own user: nobody chats with themselves', async () => {
      await mountPage({ query: { user: '11' } });

      expect(InternalChatAPI.openDirect).not.toHaveBeenCalled();
      expect(InternalChatAPI.getMessages).toHaveBeenCalledWith(5);
    });
  });

  // O defeito que motivou esta etapa: a mensagem vivia no navegador, sumia no
  // F5 e nunca chegava ao colega.
  describe('persistence', () => {
    it('loads the rooms from the server', async () => {
      const { store } = await mountPage();

      expect(InternalChatAPI.get).toHaveBeenCalled();
      expect(
        store.getters['internalChat/getChannels'].map(room => room.name)
      ).toEqual(['suporte']);
      expect(
        store.getters['internalChat/getDirects'].map(room => room.id)
      ).toEqual([5]);
    });

    it('loads the history of the room it opens', async () => {
      const { wrapper } = await mountPage();

      expect(InternalChatAPI.getMessages).toHaveBeenCalledWith(5);
      // O `#32516` vira um elemento próprio, então o texto da mensagem não é
      // contíguo - a referência tem teste dedicado mais abaixo.
      expect(wrapper.text()).toContain('Conseguiu verificar o');
      expect(wrapper.text()).toContain('Estou olhando agora.');
    });

    it('sends the message to the server instead of keeping it locally', async () => {
      const sent = {
        id: 103,
        userId: 11,
        body: 'Vou verificar.',
        createdAt: 1787000200,
        reactions: [],
        replyTo: null,
      };
      InternalChatAPI.sendMessage.mockResolvedValue({ data: sent });

      const { wrapper, store } = await mountPage();
      await wrapper.find('textarea').setValue('Vou verificar.');
      await wrapper.find('textarea').trigger('keydown', { key: 'Enter' });
      await flushPromises();

      expect(InternalChatAPI.sendMessage).toHaveBeenCalledWith(5, {
        content: 'Vou verificar.',
        replyToId: null,
        attachments: [],
      });
      // O que entra na tela é o que o servidor devolveu, com o id dele.
      expect(
        store.getters['internalChat/getRoomById'](5).messages.at(-1)
      ).toEqual(sent);
    });

    it('puts the text back and explains when the send fails', async () => {
      InternalChatAPI.sendMessage.mockRejectedValueOnce(new Error('offline'));
      const alerts = vi.spyOn(emitter, 'emit');

      const { wrapper } = await mountPage();
      await wrapper.find('textarea').setValue('Vou verificar.');
      await wrapper.find('textarea').trigger('keydown', { key: 'Enter' });
      await flushPromises();

      expect(wrapper.find('textarea').element.value).toBe('Vou verificar.');
      expect(alerts).toHaveBeenCalledWith(
        'newToastMessage',
        expect.objectContaining({
          message: 'INTERNAL_CHAT.COMPOSER.SEND_FAILED',
        })
      );
      alerts.mockRestore();
    });

    it('tells the server the room was read', async () => {
      await mountPage();

      expect(InternalChatAPI.markRead).toHaveBeenCalledWith(5);
    });
  });

  it('separates channels (first) from private conversations', async () => {
    const { wrapper } = await mountPage();

    expect(
      wrapper.findAll('aside button[aria-expanded]').map(item => item.text())
    ).toEqual([
      'INTERNAL_CHAT.SIDEBAR.CHANNELS',
      'INTERNAL_CHAT.SIDEBAR.DIRECTS',
    ]);
  });

  it('counts unread from what the server reported', async () => {
    const { store } = await mountPage();

    // A sala aberta e marcada como lida deixa de contar.
    expect(store.getters['internalChat/getUnreadCount']).toBe(0);
  });

  it('names the person on the other side of a direct conversation', async () => {
    const { wrapper } = await mountPage();

    expect(wrapper.text()).toContain('Maria Silva');
  });

  it('turns #32516 into a link to the ticket', async () => {
    const { wrapper } = await mountPage();

    const ticketButton = wrapper
      .findAll('button')
      .find(button => button.text().includes('#32516'));
    expect(ticketButton.text()).toContain('Erro na emissão da nota');

    // O numero da mensagem (#32516) e o `display_id`; a rota usa o id interno.
    // Abrir direto por `/tickets/32516` levava a OUTRO ticket.
    TicketsAPI.get.mockResolvedValueOnce({
      data: { payload: [{ id: 987, display_id: 32516 }] },
    });
    await ticketButton.trigger('click');
    await flushPromises();

    expect(TicketsAPI.get).toHaveBeenCalledWith(
      expect.objectContaining({ display_id: 32516 })
    );
    expect(holder.push).toHaveBeenCalledWith(
      expect.stringContaining('/tickets/987')
    );
    expect(holder.push).not.toHaveBeenCalledWith(
      expect.stringContaining('/tickets/32516')
    );
  });

  it('opens a channel and loads its own history', async () => {
    const { wrapper } = await mountPage();

    const channelButton = wrapper
      .findAll('aside button')
      .find(button => button.text().includes('suporte'));
    await channelButton.trigger('click');
    await flushPromises();

    expect(InternalChatAPI.getMessages).toHaveBeenCalledWith(7);
  });

  it('covers the screen with a loader until the rooms and the first conversation are ready', async () => {
    const { wrapper, resolveRooms } = await mountPage({ slowRooms: true });

    expect(wrapper.find('[data-testid="internal-chat-loading"]').exists()).toBe(
      true
    );

    resolveRooms();
    await flushPromises();
    await flushPromises();

    expect(wrapper.find('[data-testid="internal-chat-loading"]').exists()).toBe(
      false
    );
    // Já abre com a primeira conversa e o histórico dela na tela.
    expect(wrapper.text()).toContain('Estou olhando agora.');
  });

  it('keeps the conversation the person clicked while the screen is still loading', async () => {
    const { wrapper, store, resolveRooms } = await mountPage({
      slowRooms: true,
    });

    const channelButton = wrapper
      .findAll('aside button')
      .find(button => button.text().includes('suporte'));
    await channelButton.trigger('click');
    await flushPromises();

    // Só agora a tela termina de carregar - e não pode voltar para a primeira.
    resolveRooms();
    await flushPromises();
    await flushPromises();

    expect(store.state.internalChat.activeRoomId).toBe(7);
    expect(InternalChatAPI.getMessages).not.toHaveBeenCalledWith(5);
  });

  it('asks the server to toggle a reaction', async () => {
    const reacted = {
      ...MESSAGES[0],
      reactions: [{ emoji: '👍', userIds: [11] }],
    };
    InternalChatAPI.toggleReaction.mockResolvedValue({ data: reacted });

    const { wrapper, store } = await mountPage();
    const thumbsUp = wrapper
      .findAll('button')
      .find(button => button.text() === '👍');
    await thumbsUp.trigger('click');
    await flushPromises();

    expect(InternalChatAPI.toggleReaction).toHaveBeenCalledWith(5, 101, '👍');
    const message = store.getters['internalChat/getRoomById'](5).messages[0];
    expect(message.reactions).toEqual([{ emoji: '👍', userIds: [11] }]);
  });

  // Os anexos passaram a ser gravados de verdade, entao o botao deixa de ser a
  // promessa desabilitada que era no prototipo.
  it('offers attachments now that they are stored', async () => {
    const { wrapper } = await mountPage();

    const attach = wrapper
      .findAll('button')
      .find(
        button => button.attributes('title') === 'INTERNAL_CHAT.COMPOSER.ATTACH'
      );

    expect(attach).toBeDefined();
    expect(attach.attributes('disabled')).toBeUndefined();
  });
});
