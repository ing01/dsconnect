import { reactive } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import { createStore } from 'vuex';
import InternalChatPage from '../pages/InternalChatPage.vue';
import internalChat from 'dashboard/store/modules/internalChat';
import InternalChatAPI from 'dashboard/api/internalChat';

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

const mountApp = async firstPage => {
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
    data: { payload: firstPage },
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

  const wrapper = mount(InternalChatPage, {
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
  });
  await flushPromises();

  const list = wrapper.find('.py-2.overflow-y-auto.grow');
  return { wrapper, store, list };
};

const page = (from, to) =>
  Array.from({ length: to - from + 1 }, (_, index) => message(from + index));

const ids = store =>
  store.getters['internalChat/getRoomById'](5).messages.map(item => item.id);

describe('Historico do Chat interno', () => {
  it('ao rolar ate o topo carrega as anteriores sem tirar a pessoa do lugar', async () => {
    const { store, list, wrapper } = await mountApp(page(51, 100));
    InternalChatAPI.getMessages.mockResolvedValue({
      data: { payload: page(21, 50) },
    });
    const element = list.element;
    Object.defineProperty(element, 'scrollHeight', {
      configurable: true,
      get: () => ids(store).length * 20,
    });
    Object.defineProperty(element, 'clientHeight', {
      configurable: true,
      get: () => 400,
    });
    element.scrollTop = 0;

    await list.trigger('scroll');
    await flushPromises();

    expect(InternalChatAPI.getMessages).toHaveBeenLastCalledWith(5, {
      before: 51,
    });
    expect(ids(store)).toHaveLength(80);
    expect(ids(store)[0]).toBe(21);
    // Entraram 30 mensagens de 20px acima.
    expect(element.scrollTop).toBe(600);
    // Pagina incompleta: acabou o historico.
    expect(wrapper.find('[data-testid="load-older"]').exists()).toBe(false);
  });

  it('nao oferece historico quando a conversa cabe numa pagina', async () => {
    const { wrapper } = await mountApp(page(1, 3));

    expect(wrapper.find('[data-testid="load-older"]').exists()).toBe(false);
  });
});
