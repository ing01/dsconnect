import { mount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import AttendantPlayground from '../AttendantPlayground.vue';
import AgentBotsAPI from 'dashboard/api/agentBots';
import { useAlert } from 'dashboard/composables';
import pt from 'dashboard/i18n/locale/pt_BR/agentBots.json';

vi.mock('dashboard/api/agentBots', () => ({
  default: {
    playground: vi.fn(),
    playgroundResult: vi.fn(),
    playgroundReset: vi.fn(),
  },
}));
vi.mock('dashboard/api/companies', () => ({
  default: { search: vi.fn(), get: vi.fn() },
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const i18n = createI18n({
  legacy: false,
  locale: 'pt_BR',
  messages: { pt_BR: pt },
});

const mountPlayground = () =>
  mount(AttendantPlayground, {
    props: { bot: { id: 7, name: 'Agente' } },
    global: {
      plugins: [i18n],
      directives: { tooltip: {} },
      stubs: {
        Dialog: { template: '<div><slot /></div>', methods: { open() {} } },
        ComboBox: true,
      },
    },
  });

// O servidor devolve um request_id e o resultado vem depois, na busca.
const queueResults = (...results) => {
  results.forEach((result, index) => {
    AgentBotsAPI.playground.mockResolvedValueOnce({
      data: { request_id: `r${index}` },
    });
    AgentBotsAPI.playgroundResult
      .mockResolvedValueOnce({ data: { status: 'pending' } })
      .mockResolvedValueOnce({ data: result });
  });
};

const send = async (wrapper, text) => {
  await wrapper.find('input').setValue(text);
  await wrapper.find('input').trigger('keydown.enter');
  await vi.advanceTimersByTimeAsync(1500);
  await vi.advanceTimersByTimeAsync(1500);
  await flushPromises();
};

describe('AttendantPlayground', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    vi.useFakeTimers();
  });
  afterEach(() => vi.useRealTimers());

  it('envia a mensagem com o historico, espera o resultado e mostra consulta e fila', async () => {
    queueResults(
      {
        status: 'done',
        data: {
          reply: 'Qual o caso?',
          knowledge_lookups: ['buscar_regras'],
          actions: [],
          meta: {},
        },
      },
      {
        status: 'done',
        data: {
          reply: 'Vou transferir',
          handoff: { required: true, queue: 'suporte', reason: 'pediu' },
          handoff_queue: { id: 1, name: 'Suporte' },
          actions: [{ type: 'handoff', status: 'pending' }],
          knowledge_lookups: [],
          meta: { durationMs: 1500 },
        },
      }
    );
    const wrapper = mountPlayground();

    await send(wrapper, 'Como emito nota?');
    await send(wrapper, 'Quero um atendente');

    const [first, second] = AgentBotsAPI.playground.mock.calls;
    expect(second[0]).toBe(7);
    expect(second[1].text).toBe('Quero um atendente');
    expect(second[1].history).toEqual([
      { role: 'customer', text: 'Como emito nota?' },
      { role: 'assistant', text: 'Qual o caso?' },
    ]);
    expect(second[1].sessionId).toBe(first[1].sessionId);
    expect(AgentBotsAPI.playgroundResult).toHaveBeenCalledWith(7, 'r0');

    const text = wrapper.text();
    expect(text).toContain('Qual o caso?');
    expect(text).toContain('Consultou: buscar_regras');
    expect(text).toContain('Passaria para a fila: Suporte');
    expect(text).toContain('Motivo: pediu');
    expect(text).not.toContain('Ações pedidas');
  });

  it('erro do agente devolve a mensagem para o campo e avisa o motivo', async () => {
    queueResults({ status: 'error', error: 'o agente respondeu HTTP 401' });
    const wrapper = mountPlayground();

    await send(wrapper, 'Oi');

    expect(useAlert).toHaveBeenCalledWith('o agente respondeu HTTP 401');
    expect(wrapper.find('input').element.value).toBe('Oi');
    expect(wrapper.text()).not.toContain('Cliente');
  });

  it('recomecar limpa a sessao no agente e troca de sessao', async () => {
    const ok = {
      status: 'done',
      data: { reply: 'Oi', knowledge_lookups: [], actions: [], meta: {} },
    };
    queueResults(ok, ok);
    AgentBotsAPI.playgroundReset.mockResolvedValue({});
    const wrapper = mountPlayground();

    await send(wrapper, 'Oi');
    const firstSession = AgentBotsAPI.playground.mock.calls[0][1].sessionId;

    await wrapper.find('[aria-label="Recomeçar a conversa"]').trigger('click');
    expect(AgentBotsAPI.playgroundReset).toHaveBeenCalledWith(7, firstSession);

    await send(wrapper, 'De novo');
    expect(AgentBotsAPI.playground.mock.calls[1][1].sessionId).not.toBe(
      firstSession
    );
    expect(AgentBotsAPI.playground.mock.calls[1][1].history).toEqual([]);
  });
});
