import { KeepAlive, h, reactive, shallowRef } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import { createStore } from 'vuex';
import InternalChatPage from '../pages/InternalChatPage.vue';
import internalChat from 'dashboard/store/modules/internalChat';
import InternalChatAPI from 'dashboard/api/internalChat';
import {
  KEEP_ALIVE_PAGES,
  KEEP_ALIVE_MAX,
} from 'dashboard/components-next/workspace-tabs/keepAlivePages';

const { holder } = vi.hoisted(() => ({ holder: {} }));

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('vue-router', () => ({
  useRouter: () => ({ push: vi.fn(), replace: holder.replace }),
  useRoute: () => holder.route,
}));
vi.mock('dashboard/api/tickets', () => ({ default: { get: vi.fn() } }));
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
  { id: 11, name: 'João', role: 'agent', confirmed: true },
  { id: 12, name: 'Maria', role: 'agent', confirmed: true },
];
const ROOMS = [
  { id: 5, kind: 'direct', userId: 12, memberIds: [11, 12], unread: 0 },
  { id: 7, kind: 'channel', name: 'suporte', memberIds: [11, 12], unread: 0 },
];
const message = id => ({
  id,
  userId: 12,
  body: `recado ${id}`,
  createdAt: 1787000000 + id,
  reactions: [],
});

const CHAT = 'internal_chat';

const mountApp = async () => {
  const route = reactive({ name: CHAT, params: { accountId: 1 }, query: {} });
  holder.route = route;
  holder.replace = vi.fn(({ query }) => {
    route.query = Object.fromEntries(
      Object.entries(query).map(([key, value]) => [key, String(value)])
    );
  });

  InternalChatAPI.get.mockResolvedValue({
    data: { payload: structuredClone(ROOMS) },
  });
  InternalChatAPI.getMessages.mockResolvedValue({
    data: { payload: [message(101), message(102)] },
  });
  InternalChatAPI.markRead.mockResolvedValue({});

  const store = createStore({
    modules: {
      internalChat: {
        ...internalChat,
        state: structuredClone(internalChat.state),
      },
    },
    getters: {
      getCurrentUser: () => AGENTS[0],
      getCurrentRole: () => 'agent',
      'agents/getVerifiedAgents': () => AGENTS,
    },
    actions: { 'agents/get': () => Promise.resolve() },
  });

  const screen = shallowRef(InternalChatPage);
  const outra = { name: 'OutraTela', render: () => h('p', 'outra') };
  const wrapper = mount(
    {
      render: () =>
        h(KeepAlive, { include: KEEP_ALIVE_PAGES, max: KEEP_ALIVE_MAX }, () =>
          h(screen.value)
        ),
    },
    {
      attachTo: document.body,
      global: {
        plugins: [store],
        stubs: {
          Avatar: true,
          Icon: true,
          Dialog: {
            template: '<div><slot /></div>',
            methods: { open() {}, close() {} },
          },
          Button: { template: '<button />' },
          OnClickOutside: { template: '<div><slot /></div>' },
        },
      },
    }
  );
  await flushPromises();

  const page = () => wrapper.findComponent(InternalChatPage);
  const open = async roomId => {
    page().findComponent({ name: 'ChatSidebar' }).vm.$emit('select', roomId);
    await flushPromises();
  };
  const leave = async () => {
    route.name = 'home';
    route.query = {};
    screen.value = outra;
    await flushPromises();
  };
  const back = async (query = {}) => {
    route.name = CHAT;
    route.query = query;
    screen.value = InternalChatPage;
    await flushPromises();
    await new Promise(resolve => {
      requestAnimationFrame(() => requestAnimationFrame(resolve));
    });
  };
  const activeRoom = () =>
    page().findComponent({ name: 'ChatSidebar' }).props('activeRoomId');
  const receive = async (channelId, id) => {
    store.dispatch('internalChat/applyRealtimeMessage', {
      channelId,
      message: message(id),
    });
    await flushPromises();
  };
  const scroller = () => page().find('.py-2.overflow-y-auto.grow').element;

  return {
    wrapper,
    store,
    route,
    page,
    open,
    leave,
    back,
    activeRoom,
    receive,
    scroller,
  };
};

const unread = (store, id) =>
  store.getters['internalChat/getRoomById'](id).unread;

// O jsdom nao calcula layout: da' as medidas a lista de mensagens.
const measure = (element, scrollHeight) => {
  Object.defineProperty(element, 'scrollHeight', {
    configurable: true,
    get: () => scrollHeight,
  });
  Object.defineProperty(element, 'clientHeight', {
    configurable: true,
    get: () => 400,
  });
};

afterEach(() => {
  document.body.innerHTML = '';
});

describe('Chat interno ao trocar de aba', () => {
  it('a URL acompanha a conversa aberta, que e o caminho guardado na aba', async () => {
    const { route, open } = await mountApp();
    expect(route.query.room).toBe('5');

    await open(7);

    expect(route.query.room).toBe('7');
  });

  it('volta na mesma conversa, sem buscar tudo de novo', async () => {
    const { open, leave, back, activeRoom, route } = await mountApp();
    await open(7);
    InternalChatAPI.get.mockClear();
    InternalChatAPI.getMessages.mockClear();

    await leave();
    await back({ room: '7' });

    expect(activeRoom()).toBe(7);
    expect(route.query.room).toBe('7');
    expect(InternalChatAPI.get).not.toHaveBeenCalled();
    expect(InternalChatAPI.getMessages).not.toHaveBeenCalled();
  });

  it('voltando pelo menu, sem sala na URL, mantem a conversa', async () => {
    const { open, leave, back, activeRoom, route } = await mountApp();
    await open(7);

    await leave();
    await back();

    expect(activeRoom()).toBe(7);
    expect(route.query.room).toBe('7');
  });

  it('um aviso que leva a outra sala abre a sala do aviso', async () => {
    const { open, leave, back, activeRoom } = await mountApp();
    await open(7);

    await leave();
    await back({ room: '5' });

    expect(activeRoom()).toBe(5);
  });

  it('mantem a posicao de quem estava lendo o historico', async () => {
    const { leave, back, scroller } = await mountApp();
    const list = scroller();
    measure(list, 2000);
    list.scrollTop = 300;
    list.dispatchEvent(new Event('scroll'));

    await leave();
    list.scrollTop = 0;
    await back({ room: '5' });

    expect(scroller()).toBe(list);
    expect(list.scrollTop).toBe(300);
  });

  it('quem estava no fim continua no fim, ja com o que chegou', async () => {
    const { leave, back, receive, scroller } = await mountApp();
    const list = scroller();
    measure(list, 2000);
    list.scrollTop = 1600;
    list.dispatchEvent(new Event('scroll'));

    await leave();
    await receive(5, 103);
    measure(list, 2400);
    list.scrollTop = 0;
    await back({ room: '5' });

    expect(list.scrollTop).toBe(2400);
  });

  it('fora da tela a mensagem conta como nao lida, e a volta le', async () => {
    const { store, leave, back, receive, page } = await mountApp();

    await leave();
    InternalChatAPI.markRead.mockClear();
    await receive(5, 103);

    expect(unread(store, 5)).toBe(1);
    expect(InternalChatAPI.markRead).not.toHaveBeenCalled();

    await back({ room: '5' });

    expect(unread(store, 5)).toBe(0);
    expect(InternalChatAPI.markRead).toHaveBeenCalledWith(5);
    expect(page().text()).toContain('INTERNAL_CHAT.UNREAD_DIVIDER');
  });

  it('escondida, a tela ignora a rota das outras', async () => {
    const { route, leave } = await mountApp();
    await leave();
    holder.replace.mockClear();
    InternalChatAPI.getMessages.mockClear();

    route.query = { room: '7', user: '12' };
    await flushPromises();

    expect(holder.replace).not.toHaveBeenCalled();
    expect(InternalChatAPI.getMessages).not.toHaveBeenCalled();
  });

  it('mantem o que estava sendo escrito', async () => {
    const { leave, back, page } = await mountApp();
    await page().find('textarea').setValue('ainda escrevendo');

    await leave();
    await back({ room: '5' });

    expect(page().find('textarea').element.value).toBe('ainda escrevendo');
  });
});
