import { mount, flushPromises } from '@vue/test-utils';
import TicketCloseDialog from '../TicketCloseDialog.vue';
import TicketsAPI from 'dashboard/api/tickets';
import { useAlert } from 'dashboard/composables';

// Dois assuntos vivem aqui.
//
// O primeiro: o campo da mensagem nao pode ficar dentro de um `<label>`. O
// `FullEditor` traz dentro dele um `<input type="file" hidden>` - o envio de
// imagem do editor de artigos - e um `label` ao redor faz QUALQUER clique na
// area da mensagem ativar esse input, abrindo a tela de enviar arquivo do
// sistema. Anexo nunca foi pedido aqui.
//
// O segundo: o flag de e-mail. Desmarcado, a mensagem de encerramento e apenas
// REGISTRADA - o cliente ve o texto na Area do Cliente e nenhum e-mail sai -, e
// o que a pessoa desmarcou tem de chegar ao servidor.
const dispatch = vi.fn(() => Promise.resolve());
// Mesas, categorias e estagios que o dialogo enxerga; vazios por padrao.
const cadastro = { teams: [], categories: {}, columns: {} };

vi.mock('dashboard/api/tickets', () => ({
  default: { summarizeConversation: vi.fn() },
}));

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/store', async () => {
  const { computed } = await import('vue');
  return {
    useStore: () => ({ dispatch: (...a) => dispatch(...a) }),
    // Um ref, como o getter real: o template depende de ele ser desembrulhado.
    useMapGetter: name =>
      computed(() => (name === 'teams/getTeams' ? cadastro.teams : [])),
    // O dialogo le categorias e colunas da Mesa por getters que recebem o id.
    useStoreGetters: () => ({
      'ticketColumns/getCategories': {
        value: id => cadastro.categories[id] || [],
      },
      'ticketColumns/getColumns': { value: id => cadastro.columns[id] || [] },
    }),
  };
});

const ticket = (overrides = {}) => ({
  id: 1,
  display_id: 42,
  customer_email: 'cliente@exemplo.com',
  display_subject: '#42 - Erro na emissao',
  missing_close_requirements: ['customer_communication'],
  ...overrides,
});

const montar = async (props = {}) => {
  const wrapper = mount(TicketCloseDialog, {
    props: { ticket: ticket(), ...props },
    global: {
      stubs: {
        Dialog: {
          template:
            '<div><slot /><button class="confirmar" @click="$emit(\'confirm\')" /></div>',
          methods: { open() {}, close() {} },
        },
        Icon: true,
        TicketCatalogSelect: true,
        // O mesmo formato do componente real: o input de arquivo escondido e a
        // razao pela qual o `label` era um problema.
        FullEditor: {
          props: { modelValue: { type: String, default: '' } },
          emits: ['update:modelValue'],
          template:
            '<div class="editor"><input type="file" hidden /><textarea class="corpo" :value="modelValue" @input="$emit(\'update:modelValue\', $event.target.value)" /></div>',
        },
        Checkbox: {
          props: { modelValue: { type: Boolean, default: false } },
          emits: ['update:modelValue'],
          template:
            '<input class="notificar" type="checkbox" :checked="modelValue" @change="$emit(\'update:modelValue\', !modelValue)" />',
        },
      },
    },
  });
  await wrapper.vm.open();
  return wrapper;
};

// O corpo e obrigatorio: sem ele o botao de confirmar nao faz nada.
const escrever = wrapper =>
  wrapper.find('textarea.corpo').setValue('<p>Concluido</p>');

const fechar = async wrapper => {
  await escrever(wrapper);
  await wrapper.find('button.confirmar').trigger('click');
  await flushPromises();
};

const mensagemEnviada = () =>
  dispatch.mock.calls.find(
    ([acao]) => acao === 'tickets/sendCustomerCommunication'
  )?.[1];

beforeEach(() => {
  dispatch.mockClear();
  Object.assign(cadastro, { teams: [], categories: {}, columns: {} });
});

describe('TicketCloseDialog', () => {
  // Fechando pela conversa (Resolver), o assunto e a descricao se ajustam ali; o
  // botao traz o mesmo resumo por IA da tela do ticket.
  describe('Resumir conversa com IA', () => {
    const pelaConversa = () =>
      montar({
        allowEditDetails: true,
        ticket: ticket({
          title: 'Atendimento Portal - Jaqueline',
          description: 'Ticket aberto automaticamente.',
        }),
      });

    it('so aparece quando o fechamento vem da conversa', async () => {
      expect((await montar()).find('.resumir').exists()).toBe(false);
      expect((await pelaConversa()).find('.resumir').exists()).toBe(true);
    });

    it('troca a descricao e o titulo pelo resumo, ainda editaveis', async () => {
      TicketsAPI.summarizeConversation.mockResolvedValue({
        data: { message: 'Cliente pediu a nota.', title: 'Nota em lote' },
      });
      const wrapper = await pelaConversa();

      await wrapper.find('.resumir').trigger('click');
      await flushPromises();

      expect(TicketsAPI.summarizeConversation).toHaveBeenCalledWith(1);
      expect(wrapper.find('textarea').element.value).toBe(
        'Cliente pediu a nota.'
      );
      expect(wrapper.find('input[type="text"]').element.value).toBe(
        'Nota em lote'
      );
    });

    it('sem titulo no resumo, mantem o titulo que estava', async () => {
      TicketsAPI.summarizeConversation.mockResolvedValue({
        data: { message: 'Resumo.', title: '' },
      });
      const wrapper = await pelaConversa();

      await wrapper.find('.resumir').trigger('click');
      await flushPromises();

      expect(wrapper.find('textarea').element.value).toBe('Resumo.');
      expect(wrapper.find('input[type="text"]').element.value).toBe(
        'Atendimento Portal - Jaqueline'
      );
    });

    it('com erro ou resumo vazio, nao mexe no que a pessoa tinha', async () => {
      const wrapper = await pelaConversa();

      TicketsAPI.summarizeConversation.mockRejectedValueOnce(new Error('x'));
      await wrapper.find('.resumir').trigger('click');
      await flushPromises();
      TicketsAPI.summarizeConversation.mockResolvedValueOnce({
        data: { message: '' },
      });
      await wrapper.find('.resumir').trigger('click');
      await flushPromises();

      expect(wrapper.find('textarea').element.value).toBe(
        'Ticket aberto automaticamente.'
      );
      expect(wrapper.find('input[type="text"]').element.value).toBe(
        'Atendimento Portal - Jaqueline'
      );
    });
  });

  it('does not put the message editor inside a label', async () => {
    const wrapper = await montar();

    expect(wrapper.find('.editor').exists()).toBe(true);
    expect(
      wrapper.findAll('label').some(l => l.find('input[type="file"]').exists())
    ).toBe(false);
  });

  // Sem endereco nao ha mensagem, e sem mensagem nao ha editor - nem input de
  // arquivo nenhum na tela. E o ticket fecha do mesmo jeito: o servidor nem pede
  // a comunicacao nesse caso.
  it('offers no editor and does not block the close when the requester has no address', async () => {
    const wrapper = await montar({
      ticket: ticket({ customer_email: null, missing_close_requirements: [] }),
    });

    expect(wrapper.find('.editor').exists()).toBe(false);
    expect(wrapper.text()).toContain('TICKET.CLOSE.NO_EMAIL_CAN_CLOSE');

    await wrapper.find('button.confirmar').trigger('click');
    await flushPromises();

    expect(
      dispatch.mock.calls.some(
        ([acao]) => acao === 'tickets/sendCustomerCommunication'
      )
    ).toBe(false);
    expect(
      dispatch.mock.calls.some(([acao]) => acao === 'tickets/closeTicket')
    ).toBe(true);
  });

  // A Resolucao alimenta o DueRules e a documentacao: sem ela nao se fecha, e o
  // texto vai no proprio pedido de fechamento.
  describe('a Resolucao', () => {
    const semResolucao = () =>
      ticket({
        missing_close_requirements: ['resolution', 'customer_communication'],
      });

    const fecharCom = async (wrapper, texto) => {
      await escrever(wrapper);
      if (texto !== undefined) {
        await wrapper.find('textarea.resolucao').setValue(texto);
      }
      await wrapper.find('button.confirmar').trigger('click');
      await flushPromises();
    };

    const fechamento = () =>
      dispatch.mock.calls.find(([acao]) => acao === 'tickets/closeTicket')?.[1];

    it('asks for it when the ticket has none', async () => {
      const wrapper = await montar({ ticket: semResolucao() });

      expect(wrapper.find('textarea.resolucao').exists()).toBe(true);
    });

    it('does not close while it is empty or only blanks', async () => {
      const wrapper = await montar({ ticket: semResolucao() });
      await fecharCom(wrapper, '   ');

      expect(fechamento()).toBeUndefined();
    });

    it('sends it, trimmed, with the close', async () => {
      const wrapper = await montar({ ticket: semResolucao() });
      await fecharCom(wrapper, '  Preenchido o NCM e reenviada a nota.  ');

      expect(fechamento()).toEqual({
        id: 1,
        resolution: 'Preenchido o NCM e reenviada a nota.',
      });
    });

    // Ja registrada, mostra o que foi escrito em vez de pedir de novo.
    it('shows the saved one instead of asking again', async () => {
      const wrapper = await montar({
        ticket: ticket({ resolution: 'Ajustado o cadastro.' }),
      });

      expect(wrapper.find('textarea.resolucao').exists()).toBe(false);
      expect(wrapper.text()).toContain('Ajustado o cadastro.');
    });
  });

  describe('os tickets filhos', () => {
    const comFilhos = () =>
      ticket({
        children: [
          { id: 2, display_id: 43, title: 'Dev', status: 'open' },
          { id: 3, display_id: 44, title: 'Antigo', status: 'closed' },
        ],
      });
    const secao = '[data-testid="close-children"]';
    const acoes = () => dispatch.mock.calls.map(([acao]) => acao);

    it('lista so os abertos, e nao aparece sem eles', async () => {
      const comLista = await montar({ ticket: comFilhos() });

      expect(comLista.find(secao).text()).toContain('#43');
      expect(comLista.find(secao).text()).not.toContain('#44');
      expect((await montar()).find(secao).exists()).toBe(false);
    });

    it('nao fecha os filhos sem marcar a caixa', async () => {
      await fechar(await montar({ ticket: comFilhos() }));

      expect(acoes()).not.toContain('tickets/closeChildren');
    });

    it('marcada, fecha os filhos depois do pai', async () => {
      const wrapper = await montar({ ticket: comFilhos() });
      await wrapper.find(`${secao} input.notificar`).trigger('change');
      await fechar(wrapper);

      expect(acoes().indexOf('tickets/closeChildren')).toBeGreaterThan(
        acoes().indexOf('tickets/closeTicket')
      );
      expect(dispatch).toHaveBeenCalledWith('tickets/closeChildren', 1);
    });
  });

  // Sem a mensagem do servidor a pessoa via so' um erro generico.
  it('mostra o motivo da recusa devolvido pelo servidor', async () => {
    const wrapper = await montar();
    dispatch.mockImplementationOnce(() => Promise.resolve());
    const refusal = Object.assign(new Error('422'), {
      response: { data: { message: 'Categoria não é válida' } },
    });
    dispatch.mockImplementationOnce(() => Promise.reject(refusal));
    await fechar(wrapper);

    expect(useAlert).toHaveBeenCalledWith('Categoria não é válida');
  });

  describe('Mesa, Categoria e Estagio', () => {
    beforeEach(() => {
      Object.assign(cadastro, {
        teams: [
          { id: 10, name: 'Suporte' },
          { id: 20, name: 'Especialista' },
        ],
        categories: {
          10: [
            { id: 101, team_id: 10, name: 'Duvida' },
            { id: 102, team_id: 10, name: 'Erro' },
          ],
          20: [
            {
              id: 201,
              team_id: 20,
              name: 'Erro',
              default_ticket_column_id: 2002,
            },
          ],
        },
        columns: {
          10: [{ id: 1001, name: 'Triagem' }],
          20: [
            { id: 2001, name: 'Suporte' },
            { id: 2002, name: 'Analise' },
          ],
        },
      });
    });

    const mesa = w => w.find('select.routing-team');
    const categoria = w => w.find('select.routing-category');
    const estagio = w => w.find('select.routing-stage');
    const nomes = select =>
      select
        .findAll('option')
        .slice(1)
        .map(option => option.text());
    const escolhido = select =>
      select.element.options[select.element.selectedIndex]?.textContent.trim();
    const noSuporte = (extra = {}) =>
      montar({
        ticket: ticket({
          team_id: 10,
          ticket_category_id: 101,
          ticket_column_id: 1001,
          ...extra,
        }),
      });

    it('mostra a Mesa primeiro, depois Categoria e Estagio', async () => {
      const wrapper = await noSuporte();

      expect(
        wrapper.findAll('select').map(select => select.classes()[0])
      ).toEqual(['routing-team', 'routing-category', 'routing-stage']);
    });

    it('sem Mesa, bloqueia Categoria e Estagio', async () => {
      const wrapper = await montar();

      expect(escolhido(mesa(wrapper))).toBe('TICKET.CLOSE.ROUTING_TEAM_NONE');
      expect(categoria(wrapper).element.disabled).toBe(true);
      expect(estagio(wrapper).element.disabled).toBe(true);
      expect(escolhido(categoria(wrapper))).toBe(
        'TICKET.CLOSE.ROUTING_TEAM_FIRST'
      );
      expect(escolhido(estagio(wrapper))).toBe(
        'TICKET.CLOSE.ROUTING_TEAM_FIRST'
      );
    });

    it('ao escolher a Mesa, libera os campos com o que e dela', async () => {
      const wrapper = await montar();

      await mesa(wrapper).setValue('20');

      expect(categoria(wrapper).element.disabled).toBe(false);
      expect(estagio(wrapper).element.disabled).toBe(false);
      expect(nomes(categoria(wrapper))).toEqual(['Erro']);
      expect(nomes(estagio(wrapper))).toEqual(['Suporte', 'Analise']);
      expect(escolhido(estagio(wrapper))).toBe('Suporte');
    });

    it('trocando a Mesa, mantem a Categoria de mesmo nome e o estagio padrao', async () => {
      const wrapper = await noSuporte({ ticket_category_id: 102 });

      await mesa(wrapper).setValue('20');

      expect(escolhido(categoria(wrapper))).toBe('Erro');
      expect(escolhido(estagio(wrapper))).toBe('Analise');
    });

    it('sem Categoria de mesmo nome, deixa para a pessoa escolher', async () => {
      const wrapper = await noSuporte();

      await mesa(wrapper).setValue('20');

      expect(escolhido(categoria(wrapper))).toBe(
        'TICKET.CLOSE.ROUTING_CATEGORY_NONE'
      );
      expect(nomes(categoria(wrapper))).toEqual(['Erro']);
    });

    it('envia a combinacao escolhida junto com o fechamento', async () => {
      const wrapper = await montar();

      await mesa(wrapper).setValue('20');
      await categoria(wrapper).setValue('201');
      await fechar(wrapper);

      expect(dispatch).toHaveBeenCalledWith('tickets/transferTicket', {
        id: 1,
        team_id: 20,
        ticket_column_id: 2002,
        ticket_category_id: 201,
        status: 'closed',
        resolution: undefined,
      });
    });

    it('sem mexer em nada, fecha sem transferir', async () => {
      await fechar(await noSuporte());

      const acoes = dispatch.mock.calls.map(([acao]) => acao);
      expect(acoes).toContain('tickets/closeTicket');
      expect(acoes).not.toContain('tickets/transferTicket');
    });

    it('mostra a Categoria antiga de outra Mesa ate a Mesa ser trocada', async () => {
      const wrapper = await noSuporte({ ticket_category_id: 201 });

      expect(escolhido(categoria(wrapper))).toBe('Erro');
      expect(nomes(categoria(wrapper))).toEqual(['Duvida', 'Erro', 'Erro']);

      await mesa(wrapper).setValue('20');

      expect(nomes(categoria(wrapper))).toEqual(['Erro']);
    });
  });

  describe('o flag de e-mail', () => {
    it('comes checked, so the usual case sends the e-mail', async () => {
      const wrapper = await montar();
      await fechar(wrapper);

      expect(mensagemEnviada()).toMatchObject({
        closing: true,
        notifyCustomer: true,
      });
    });

    // O ponto central: sem isto o flag seria enfeite e o e-mail sairia igual.
    it('travels as false once unchecked', async () => {
      const wrapper = await montar();
      await wrapper.find('input.notificar').trigger('change');
      await fechar(wrapper);

      expect(mensagemEnviada()).toMatchObject({ notifyCustomer: false });
    });

    // A mensagem registrada tambem fecha o ticket - e o servidor que trata os
    // dois casos como comunicacao cumprida.
    it('still closes the ticket', async () => {
      const wrapper = await montar();
      await wrapper.find('input.notificar').trigger('change');
      await fechar(wrapper);

      expect(dispatch).toHaveBeenCalledWith('tickets/closeTicket', {
        id: 1,
        resolution: undefined,
      });
    });

    // Sem envio nao ha destinatario nem assunto, e mostra-los descreveria uma
    // mensagem que nao vai sair.
    it('stops showing recipient and subject when nothing will be e-mailed', async () => {
      const wrapper = await montar();
      expect(wrapper.text()).toContain('cliente@exemplo.com');

      await wrapper.find('input.notificar').trigger('change');

      expect(wrapper.text()).not.toContain('cliente@exemplo.com');
    });
  });

  // Ticket filho de Desenvolvimento: o pai recebe o modulo e a versao em que ele terminou.
  describe('o modulo e a versao', () => {
    const doFilho = () => {
      cadastro.teams = [{ id: 7, development_module_enabled: true }];
      return ticket({
        team_id: 7,
        parent_id: 99,
        missing_close_requirements: ['customer_communication'],
      });
    };

    const fecharCom = async (wrapper, texto) => {
      await escrever(wrapper);
      if (texto !== undefined) {
        await wrapper
          .find('[data-testid="close-module-version"]')
          .setValue(texto);
      }
      await wrapper.find('button.confirmar').trigger('click');
      await flushPromises();
    };

    const fechamento = () =>
      dispatch.mock.calls.find(([acao]) => acao === 'tickets/closeTicket')?.[1];

    it('so aparece no ticket filho de Desenvolvimento', async () => {
      const comPedido = await montar({ ticket: doFilho() });
      const semPedido = await montar();

      expect(
        comPedido.find('[data-testid="close-module-version"]').exists()
      ).toBe(true);
      expect(
        semPedido.find('[data-testid="close-module-version"]').exists()
      ).toBe(false);
    });

    it('em branco, fecha assim mesmo e sem mandar versao', async () => {
      const wrapper = await montar({ ticket: doFilho() });

      await fecharCom(wrapper, '   ');

      expect(fechamento()).toBeDefined();
      expect(fechamento().moduleVersion).toBeUndefined();
    });

    it('manda o texto, sem as pontas, junto do fechamento', async () => {
      const wrapper = await montar({ ticket: doFilho() });

      await fecharCom(wrapper, '  DS Vendas: 2026.12.3 ');

      expect(fechamento()).toMatchObject({
        id: 1,
        moduleVersion: 'DS Vendas: 2026.12.3',
      });
    });

    it('volta preenchido com a versao que o ticket ja tem', async () => {
      const wrapper = await montar({
        ticket: { ...doFilho(), module_version: 'Financas: 5.1' },
      });

      expect(
        wrapper.find('[data-testid="close-module-version"]').element.value
      ).toBe('Financas: 5.1');
    });
  });
});
