import { reactive } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import TicketComments from '../../TicketComments.vue';
import TicketCustomerCommunication from '../../detail/TicketCustomerCommunication.vue';
import TicketCommunicationTab from '../../detail/TicketCommunicationTab.vue';
import TeamMentionSelect from '../TeamMentionSelect.vue';
import TicketsAPI from 'dashboard/api/tickets';
import { notificationDestinationFor } from 'dashboard/routes/dashboard/inbox/helpers/notificationDestination';
import { NOTIFICATION_TYPES_MAPPING } from 'dashboard/routes/dashboard/inbox/helpers/InboxViewHelpers';
import { NOTIFICATION_TYPES } from 'dashboard/routes/dashboard/settings/profile/constants';
import { reloadDrafts } from 'dashboard/helper/textDrafts';

const { rota } = vi.hoisted(() => ({ rota: { value: null } }));

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('vue-router', () => ({
  useRoute: () => rota.value,
  useRouter: () => ({ push: vi.fn() }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/api/contacts', () => ({
  default: { getAttendance: vi.fn(() => Promise.resolve({ data: {} })) },
}));

const dispatch = vi.fn(() => Promise.resolve());
const agents = [
  { id: 9, name: 'Eu' },
  { id: 12, name: 'Carla' },
  { id: 11, name: 'Ana' },
];
const comentarios = [
  {
    id: 1,
    content: 'confere',
    created_at: 1787000000,
    user: { id: 9, name: 'Eu' },
    mentioned_user_ids: [11, 12, 999],
  },
];
const $store = {
  dispatch: (...args) => dispatch(...args),
  getters: {
    getCurrentAccountId: 1,
    getCurrentUserID: 9,
    getCannedResponses: [],
    'agents/getVerifiedAgents': agents,
    'tickets/getComments': () => comentarios,
    'tickets/getUIFlags': {},
  },
};

const global = {
  mocks: { $t: key => key },
  plugins: [
    {
      install: app => {
        app.config.globalProperties.$store = $store;
      },
    },
  ],
  stubs: {
    Icon: true,
    Spinner: true,
    WootLabel: true,
    TicketFileInput: true,
    ComposeConversation: true,
    Checkbox: true,
    OnClickOutside: { template: '<div><slot /></div>' },
    DropdownMenu: {
      props: ['menuItems'],
      emits: ['action'],
      template: `<div class="menu"><button v-for="item in menuItems" :key="item.value" type="button" :data-person="item.value" @click="$emit('action', item)">{{ item.label }}</button></div>`,
    },
    FullEditor: {
      props: { modelValue: { type: String, default: '' } },
      emits: ['update:modelValue'],
      template:
        '<textarea class="corpo" :value="modelValue" @input="$emit(\'update:modelValue\', $event.target.value)" />',
    },
    Button: {
      props: { label: { type: String, default: '' } },
      emits: ['click'],
      template:
        '<button type="button" :data-label="label" @click="$emit(\'click\')">{{ label }}</button>',
    },
    NextButton: {
      props: { label: { type: String, default: '' } },
      emits: ['click'],
      template:
        '<button type="button" :data-label="label" @click="$emit(\'click\')">{{ label }}</button>',
    },
  },
};

const ticket = (overrides = {}) => ({
  id: 7,
  customer_email: 'cliente@exemplo.com',
  customer_communications: [],
  conversations: [],
  ...overrides,
});

const abrirLista = wrapper =>
  wrapper.find('[data-testid="followers-toggle"]').trigger('click');
const marcar = async (wrapper, id) => {
  if (!wrapper.find('.menu').exists()) await abrirLista(wrapper);
  await wrapper.find(`[data-person="${id}"]`).trigger('click');
};
const marcados = wrapper =>
  wrapper
    .findAll('[data-testid^="follower-chip-"]')
    .map(chip => chip.text().trim());
const chamada = acao =>
  dispatch.mock.calls.find(([name]) => name === acao)?.[1];
const falharEm = acao =>
  dispatch.mockImplementation(name =>
    name === acao ? Promise.reject(new Error('x')) : Promise.resolve()
  );

beforeEach(() => {
  localStorage.clear();
  reloadDrafts();
  rota.value = reactive({ params: { accountId: 1 }, query: {} });
  dispatch.mockReset();
  dispatch.mockImplementation(() => Promise.resolve());
});

describe('Marcar pessoas', () => {
  it('oferece a equipe em ordem alfabetica, sem quem esta escrevendo', async () => {
    const wrapper = mount(TeamMentionSelect, { global });

    await abrirLista(wrapper);

    expect(wrapper.findAll('[data-person]').map(item => item.text())).toEqual([
      'Ana',
      'Carla',
    ]);
    expect(dispatch).toHaveBeenCalledWith('agents/get');
  });

  it('avisa que o cliente nao ve a marcacao no lado do cliente', () => {
    const interno = mount(TeamMentionSelect, { global });
    const cliente = mount(TeamMentionSelect, {
      props: { customerSide: true },
      global,
    });

    expect(interno.text()).toContain('TICKET.MENTIONS.HINT');
    expect(interno.text()).not.toContain('TICKET.MENTIONS.HINT_CUSTOMER');
    expect(cliente.text()).toContain('TICKET.MENTIONS.HINT_CUSTOMER');
  });

  describe.each([
    [
      'comentario interno',
      () => mount(TicketComments, { props: { ticketId: 7 }, global }),
      'textarea',
      'TICKET.COMMENTS.SUBMIT',
      'tickets/createComment',
    ],
    [
      'mensagem ao cliente',
      () =>
        mount(TicketCustomerCommunication, {
          props: { ticket: ticket() },
          global,
        }),
      'textarea.corpo',
      'TICKET.COMMUNICATION.SEND',
      'tickets/sendCustomerCommunication',
    ],
  ])('no %s', (_nome, montar, campo, botao, acao) => {
    const enviar = async wrapper => {
      await wrapper.find(`[data-label="${botao}"]`).trigger('click');
      await flushPromises();
    };
    const preparar = async () => {
      const wrapper = montar();
      await wrapper.find(campo).setValue('veja isto');
      await marcar(wrapper, 11);
      await marcar(wrapper, 12);
      return wrapper;
    };

    it('envia quem foi marcado e limpa em seguida', async () => {
      const wrapper = await preparar();

      await enviar(wrapper);

      expect(chamada(acao).mentionedUserIds).toEqual([11, 12]);
      expect(marcados(wrapper)).toEqual([]);
      expect(marcados(montar())).toEqual([]);
    });

    it('sem marcar ninguem, envia a lista vazia', async () => {
      const wrapper = montar();
      await wrapper.find(campo).setValue('sozinho');

      await enviar(wrapper);

      expect(chamada(acao).mentionedUserIds).toEqual([]);
    });

    it('permite tirar uma pessoa antes de enviar', async () => {
      const wrapper = await preparar();
      await wrapper.find('[data-testid="follower-remove-11"]').trigger('click');

      await enviar(wrapper);

      expect(chamada(acao).mentionedUserIds).toEqual([12]);
    });

    it('a marcacao volta junto com o rascunho', async () => {
      (await preparar()).unmount();
      reloadDrafts();

      const wrapper = montar();

      expect(wrapper.find(campo).element.value).toBe('veja isto');
      expect(marcados(wrapper)).toEqual(['Ana', 'Carla']);
    });

    it('descartar o rascunho tira tambem a marcacao', async () => {
      (await preparar()).unmount();
      const wrapper = montar();

      await wrapper.find('[data-testid="draft-discard"]').trigger('click');

      expect(wrapper.find(campo).element.value).toBe('');
      expect(marcados(wrapper)).toEqual([]);
    });

    it('se o envio falhar, a marcacao fica', async () => {
      falharEm(acao);
      const wrapper = await preparar();

      await enviar(wrapper);

      expect(marcados(wrapper)).toEqual(['Ana', 'Carla']);
    });
  });

  it('a marcacao de um lado nao passa para o outro nem para outro ticket', async () => {
    const interno = mount(TicketComments, { props: { ticketId: 7 }, global });
    await marcar(interno, 11);

    const cliente = mount(TicketCustomerCommunication, {
      props: { ticket: ticket() },
      global,
    });
    expect(marcados(cliente)).toEqual([]);

    await interno.setProps({ ticketId: 8 });
    expect(marcados(interno)).toEqual([]);
  });

  it('mostra quem foi marcado, ignorando quem saiu da conta', () => {
    const wrapper = mount(TicketComments, { props: { ticketId: 7 }, global });
    const linha = wrapper.find('[data-testid="mentioned-people"]');

    expect(linha.exists()).toBe(true);
    expect(linha.text()).toContain('TICKET.MENTIONS.MENTIONED');
  });
});

describe('Pedidos ao servidor', () => {
  const posts = () => {
    const post = vi.fn(() => Promise.resolve({}));
    window.axios = { post };
    return post;
  };

  it('manda os marcados no comentario, so quando ha', () => {
    const post = posts();

    TicketsAPI.createComment(7, 'oi');
    TicketsAPI.createComment(7, 'oi', [], [11]);

    expect(post.mock.calls[0][1]).toEqual({
      ticket_comment: { content: 'oi' },
    });
    expect(post.mock.calls[1][1].ticket_comment.mentioned_user_ids).toEqual([
      11,
    ]);
  });

  it('manda os marcados junto dos arquivos', () => {
    const post = posts();
    const arquivo = new File(['x'], 'a.png');

    TicketsAPI.createComment(7, 'oi', [arquivo], [11, 12]);
    TicketsAPI.sendCustomerCommunication(7, {
      body: 'oi',
      attachments: [arquivo],
      mentionedUserIds: [12],
    });

    expect(
      post.mock.calls[0][1].getAll('ticket_comment[mentioned_user_ids][]')
    ).toEqual(['11', '12']);
    expect(post.mock.calls[1][1].getAll('mentioned_user_ids[]')).toEqual([
      '12',
    ]);
  });

  it('manda os marcados na mensagem ao cliente', () => {
    const post = posts();

    TicketsAPI.sendCustomerCommunication(7, { body: 'a' });
    TicketsAPI.sendCustomerCommunication(7, {
      body: 'a',
      mentionedUserIds: [11],
    });

    expect(post.mock.calls[0][1]).not.toHaveProperty('mentioned_user_ids');
    expect(post.mock.calls[1][1].mentioned_user_ids).toEqual([11]);
  });
});

describe('Aviso de marcacao', () => {
  const aviso = channel => ({
    primaryActorType: 'Ticket',
    primaryActor: { id: 7 },
    notificationType: 'ticket_mention',
    meta: { channel },
  });

  it('abre a aba Comunicacao no lado do texto', () => {
    expect(notificationDestinationFor(aviso('internal'), 1)).toEqual({
      name: 'ticket_detail',
      params: { accountId: 1, ticketId: 7 },
      query: { tab: 'communication' },
    });
    expect(notificationDestinationFor(aviso('customer'), 1).query).toEqual({
      tab: 'communication',
      channel: 'customer',
    });
  });

  it('tem icone na lista e opcao nas preferencias', () => {
    expect(NOTIFICATION_TYPES_MAPPING.TICKET_MENTION).toHaveLength(2);
    expect(NOTIFICATION_TYPES.map(type => type.value)).toContain(
      'ticket_mention'
    );
  });

  const aba = () =>
    mount(TicketCommunicationTab, {
      props: { ticket: ticket() },
      global: {
        ...global,
        stubs: {
          ...global.stubs,
          TicketComments: { template: '<div class="lado-interno" />' },
          TicketCustomerCommunication: {
            template: '<div class="lado-cliente" />',
          },
        },
      },
    });

  it('o link do cliente abre o lado do cliente', () => {
    rota.value.query = { tab: 'communication', channel: 'customer' };

    expect(aba().find('.lado-cliente').exists()).toBe(true);
  });

  it('muda de lado com a aba ja aberta', async () => {
    const wrapper = aba();
    expect(wrapper.find('.lado-interno').exists()).toBe(true);

    rota.value.query = { tab: 'communication', channel: 'customer' };
    await flushPromises();
    expect(wrapper.find('.lado-cliente').exists()).toBe(true);

    // Em seguida, um aviso de comentario interno.
    rota.value.query = { tab: 'communication' };
    await flushPromises();
    expect(wrapper.find('.lado-interno').exists()).toBe(true);
  });
});
