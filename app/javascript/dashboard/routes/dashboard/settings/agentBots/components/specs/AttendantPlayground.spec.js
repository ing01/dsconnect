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

const TEXT_INPUT = 'input:not([type="file"])';

const send = async (wrapper, text) => {
  await wrapper.find(TEXT_INPUT).setValue(text);
  await wrapper.find(TEXT_INPUT).trigger('keydown.enter');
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
    expect(wrapper.find(TEXT_INPUT).element.value).toBe('Oi');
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

  describe('imagem', () => {
    const ok = {
      status: 'done',
      data: {
        reply: 'Vi o print',
        knowledge_lookups: [],
        actions: [],
        meta: {},
      },
    };

    beforeEach(() => {
      URL.createObjectURL = vi.fn(() => 'blob:preview');
    });

    const pickImage = async (wrapper, file) => {
      const input = wrapper.find('[data-test="playground-image-input"]');
      Object.defineProperty(input.element, 'files', {
        value: [file],
        configurable: true,
      });
      await input.trigger('change');
    };

    const png = (size = 10) =>
      new File([new Uint8Array(size)], 'erro.png', { type: 'image/png' });

    it('envia so a imagem, sem texto, e mostra no balao do cliente', async () => {
      queueResults(ok, ok);
      const wrapper = mountPlayground();

      await pickImage(wrapper, png());
      expect(wrapper.text()).toContain('erro.png');
      await send(wrapper, '');

      const [, payload] = AgentBotsAPI.playground.mock.calls[0];
      expect(payload.image.name).toBe('erro.png');
      expect(payload.text).toBe('');
      expect(wrapper.find('img[src="blob:preview"]').exists()).toBe(true);
      expect(wrapper.text()).toContain('Vi o print');
      expect(wrapper.text()).not.toContain('erro.png');

      // A imagem nao vai de novo na proxima mensagem; no historico vira [imagem].
      await send(wrapper, 'E agora?');
      const [, next] = AgentBotsAPI.playground.mock.calls[1];
      expect(next.image).toBeNull();
      expect(next.history[0]).toEqual({ role: 'customer', text: '[imagem]' });
    });

    it('cola um print com Ctrl+V', async () => {
      const wrapper = mountPlayground();
      const event = new Event('paste', { cancelable: true });
      event.clipboardData = { files: [png()] };

      wrapper.find(TEXT_INPUT).element.dispatchEvent(event);
      await flushPromises();

      expect(wrapper.text()).toContain('erro.png');
    });

    it('recusa arquivo grande demais ou de outro tipo', async () => {
      const wrapper = mountPlayground();

      await pickImage(wrapper, png(4 * 1024 * 1024));
      await pickImage(
        wrapper,
        new File(['x'], 'nota.pdf', { type: 'application/pdf' })
      );

      expect(useAlert).toHaveBeenCalledTimes(2);
      expect(useAlert).toHaveBeenCalledWith(
        'A imagem precisa ser PNG, JPEG, GIF ou WebP e ter até 3,5 MB.'
      );
      expect(wrapper.text()).not.toContain('nota.pdf');
    });

    it('erro do agente devolve a imagem para o campo', async () => {
      queueResults({ status: 'error', error: 'imagem recusada' });
      const wrapper = mountPlayground();

      await pickImage(wrapper, png());
      await send(wrapper, 'Olha isso');

      expect(useAlert).toHaveBeenCalledWith('imagem recusada');
      expect(wrapper.text()).toContain('erro.png');
    });
  });
});
