import { mount, flushPromises } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import AttendantPlayground from '../AttendantPlayground.vue';
import AgentBotsAPI from 'dashboard/api/agentBots';
import pt from 'dashboard/i18n/locale/pt_BR/agentBots.json';

vi.mock('dashboard/api/agentBots', () => ({
  default: { playground: vi.fn(), playgroundReset: vi.fn() },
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

describe('AttendantPlayground', () => {
  beforeEach(() => vi.clearAllMocks());

  it('envia a mensagem com o historico e mostra consulta e fila do handoff', async () => {
    AgentBotsAPI.playground
      .mockResolvedValueOnce({
        data: {
          reply: 'Qual o caso?',
          knowledge_lookups: ['buscar_regras'],
          actions: [],
          meta: {},
        },
      })
      .mockResolvedValueOnce({
        data: {
          reply: 'Vou transferir',
          handoff: { required: true, queue: 'suporte', reason: 'pediu' },
          handoff_queue: { id: 1, name: 'Suporte' },
          actions: [{ type: 'handoff', status: 'pending' }],
          knowledge_lookups: [],
          meta: { durationMs: 1500 },
        },
      });
    const wrapper = mountPlayground();

    await wrapper.find('input').setValue('Como emito nota?');
    await wrapper.find('input').trigger('keydown.enter');
    await flushPromises();
    await wrapper.find('input').setValue('Quero um atendente');
    await wrapper.find('input').trigger('keydown.enter');
    await flushPromises();

    const [, second] = AgentBotsAPI.playground.mock.calls;
    expect(second[0]).toBe(7);
    expect(second[1].text).toBe('Quero um atendente');
    expect(second[1].history).toEqual([
      { role: 'customer', text: 'Como emito nota?' },
      { role: 'assistant', text: 'Qual o caso?' },
    ]);
    expect(second[1].sessionId).toBe(
      AgentBotsAPI.playground.mock.calls[0][1].sessionId
    );

    const text = wrapper.text();
    expect(text).toContain('Consultou: buscar_regras');
    expect(text).toContain('Passaria para a fila: Suporte');
    expect(text).toContain('Motivo: pediu');
    expect(text).not.toContain('Ações pedidas');
  });

  it('recomecar limpa a sessao no agente e troca de sessao', async () => {
    AgentBotsAPI.playground.mockResolvedValue({
      data: { reply: 'Oi', knowledge_lookups: [], actions: [], meta: {} },
    });
    AgentBotsAPI.playgroundReset.mockResolvedValue({});
    const wrapper = mountPlayground();

    await wrapper.find('input').setValue('Oi');
    await wrapper.find('input').trigger('keydown.enter');
    await flushPromises();
    const firstSession = AgentBotsAPI.playground.mock.calls[0][1].sessionId;

    await wrapper.find('[aria-label="Recomeçar a conversa"]').trigger('click');
    expect(AgentBotsAPI.playgroundReset).toHaveBeenCalledWith(7, firstSession);

    await wrapper.find('input').setValue('De novo');
    await wrapper.find('input').trigger('keydown.enter');
    await flushPromises();
    expect(AgentBotsAPI.playground.mock.calls[1][1].sessionId).not.toBe(
      firstSession
    );
    expect(AgentBotsAPI.playground.mock.calls[1][1].history).toEqual([]);
  });
});
