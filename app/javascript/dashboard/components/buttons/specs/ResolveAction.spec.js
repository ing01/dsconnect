import { ref } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import ResolveAction from '../ResolveAction.vue';
import TicketsAPI from 'dashboard/api/tickets';
import { useAlert } from 'dashboard/composables';

const holder = vi.hoisted(() => ({}));

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/emitter', () => ({ useEmitter: vi.fn() }));
vi.mock('dashboard/composables/useKeyboardEvents', () => ({
  useKeyboardEvents: events => {
    holder.keys = events;
  },
}));
vi.mock('dashboard/composables/useConversationRequiredAttributes', () => ({
  useConversationRequiredAttributes: () => ({
    checkMissingAttributes: () => holder.missing,
  }),
}));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch: (...args) => holder.dispatch(...args) }),
  useStoreGetters: () => ({ getSelectedChat: holder.chat }),
}));
vi.mock('dashboard/api/tickets', () => ({
  default: { getByConversation: vi.fn() },
}));
vi.mock('dashboard/api/inbox/conversation', () => ({ default: {} }));

const conversa = id => ({ id, status: 'open', custom_attributes: {} });
const comTicket = () =>
  TicketsAPI.getByConversation.mockResolvedValue({
    data: { payload: [{ id: 90, status: 'open' }] },
  });

const montar = () =>
  mount(ResolveAction, {
    global: {
      directives: { onClickaway: {} },
      stubs: {
        ButtonGroup: { template: '<div><slot /></div>' },
        Button: {
          props: ['label', 'isLoading'],
          emits: ['click'],
          template:
            '<button type="button" :data-label="label" :data-loading="isLoading" @click="$emit(\'click\')" />',
        },
        TicketCloseDialog: {
          name: 'TicketCloseDialog',
          emits: ['closed', 'leftOpen', 'cancel'],
          methods: { open() {} },
          template: '<div class="janela-ticket" />',
        },
        ConversationCancelDialog: true,
        ConversationResolveAttributesModal: {
          name: 'ConversationResolveAttributesModal',
          emits: ['submit'],
          methods: {
            open(...args) {
              holder.attributes = args;
            },
          },
          template: '<div />',
        },
        WootDropdownMenu: true,
        WootDropdownItem: true,
      },
    },
  });

const botao = wrapper =>
  wrapper.find('[data-label="CONVERSATION.HEADER.RESOLVE_ACTION"]');
const resolver = async wrapper => {
  await botao(wrapper).trigger('click');
  await flushPromises();
};
const janela = wrapper => wrapper.findComponent({ name: 'TicketCloseDialog' });
const mudancas = () =>
  holder.dispatch.mock.calls.filter(([name]) => name === 'toggleStatus');
const carregando = wrapper => botao(wrapper).attributes('data-loading');

beforeEach(() => {
  holder.chat = ref(conversa(1316));
  holder.missing = { hasMissing: false, missing: [] };
  holder.dispatch = vi.fn(name =>
    name === 'tickets/fetchTicket'
      ? Promise.resolve({ id: 90, display_id: 90 })
      : Promise.resolve()
  );
  useAlert.mockClear();
  TicketsAPI.getByConversation.mockReset();
  TicketsAPI.getByConversation.mockResolvedValue({ data: { payload: [] } });
});

describe('ResolveAction', () => {
  it('sem ticket, resolve a conversa', async () => {
    const wrapper = montar();

    await resolver(wrapper);

    expect(mudancas()[0][1]).toMatchObject({
      conversationId: 1316,
      status: 'resolved',
    });
    expect(useAlert).toHaveBeenCalledWith('CONVERSATION.CHANGE_STATUS');
    expect(carregando(wrapper)).toBe('false');
  });

  it('recusada pelo servidor, mostra o motivo e libera o botao', async () => {
    holder.dispatch = vi.fn(() =>
      Promise.reject(
        Object.assign(new Error('422'), {
          response: { data: { error: 'Sem permissao' } },
        })
      )
    );
    const wrapper = montar();

    await resolver(wrapper);

    expect(useAlert).toHaveBeenCalledWith('Sem permissao');
    expect(useAlert).not.toHaveBeenCalledWith('CONVERSATION.CHANGE_STATUS');
    expect(carregando(wrapper)).toBe('false');
  });

  it('se o ticket nao carregar, avisa e nao resolve', async () => {
    comTicket();
    holder.dispatch = vi.fn(() => Promise.reject(new Error('500')));
    const wrapper = montar();

    await resolver(wrapper);

    expect(useAlert).toHaveBeenCalledWith(
      'CONVERSATION.RESOLVE_TICKET_LOAD_ERROR'
    );
    expect(mudancas()).toHaveLength(0);
    expect(carregando(wrapper)).toBe('false');
  });

  it.each(['closed', 'leftOpen'])(
    'com ticket, resolve depois da janela (%s)',
    async decisao => {
      comTicket();
      const wrapper = montar();
      await resolver(wrapper);
      expect(mudancas()).toHaveLength(0);

      janela(wrapper).vm.$emit(decisao);
      janela(wrapper).vm.$emit('cancel');
      await flushPromises();

      expect(mudancas()).toHaveLength(1);
      expect(janela(wrapper).exists()).toBe(false);
    }
  );

  it('cancelando a janela, nada muda', async () => {
    comTicket();
    const wrapper = montar();
    await resolver(wrapper);

    janela(wrapper).vm.$emit('cancel');
    await flushPromises();

    expect(mudancas()).toHaveLength(0);
    expect(carregando(wrapper)).toBe('false');
  });

  it('resolve a conversa do clique, mesmo trocando antes da resposta', async () => {
    let responder;
    TicketsAPI.getByConversation.mockReturnValue(
      new Promise(resolve => {
        responder = () => resolve({ data: { payload: [] } });
      })
    );
    const wrapper = montar();
    await botao(wrapper).trigger('click');

    holder.chat.value = conversa(2000);
    responder();
    await flushPromises();

    expect(mudancas()).toHaveLength(1);
    expect(mudancas()[0][1].conversationId).toBe(1316);
  });

  it('o atalho que pula para a proxima resolve a atual', async () => {
    montar();
    const resolvendo = holder.keys['$mod+Alt+KeyE'].action({
      preventDefault: vi.fn(),
    });
    holder.chat.value = conversa(2000);
    await resolvendo;
    await flushPromises();

    expect(mudancas()[0][1].conversationId).toBe(1316);
  });

  it('um segundo clique durante a consulta nao duplica', async () => {
    const wrapper = montar();

    botao(wrapper).trigger('click');
    botao(wrapper).trigger('click');
    await flushPromises();

    expect(TicketsAPI.getByConversation).toHaveBeenCalledTimes(1);
    expect(mudancas()).toHaveLength(1);
  });

  it('campos obrigatorios valem para a conversa do clique', async () => {
    holder.missing = { hasMissing: true, missing: ['motivo'] };
    const wrapper = montar();
    await resolver(wrapper);
    const context = holder.attributes[2];
    holder.chat.value = conversa(2000);

    wrapper
      .findComponent({ name: 'ConversationResolveAttributesModal' })
      .vm.$emit('submit', { attributes: { motivo: 'ok' }, context });
    await flushPromises();

    expect(mudancas()[0][1]).toMatchObject({
      conversationId: 1316,
      customAttributes: { motivo: 'ok' },
    });
  });
});
