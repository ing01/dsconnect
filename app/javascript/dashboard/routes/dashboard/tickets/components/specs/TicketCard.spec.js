import { mount } from '@vue/test-utils';
import TicketCard from '../TicketCard.vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';

const ticket = (overrides = {}) => ({
  id: 11,
  display_id: 26,
  title: 'Erro na emissão da nota',
  status: 'open',
  priority: 'medium',
  assignee_id: null,
  conversation_ids: [],
  ...overrides,
});

const mountCard = (props = {}, role = 'agent', extraGetters = {}) =>
  mount(TicketCard, {
    props: { ticket: ticket(), agents: [], ...props },
    global: {
      mocks: {
        $t: key => key,
        $store: { getters: { getCurrentRole: role, ...extraGetters } },
      },
      stubs: {
        // O menu e teleportado para o body, para escapar do recorte da coluna
        // do Kanban. Aqui ele volta a renderizar no lugar, que e o que estes
        // testes consultam - eles verificam o conteudo do menu, nao onde ele
        // aparece na pagina.
        teleport: true,
        Icon: true,
        Avatar: true,
        WootLabel: true,
        OnClickOutside: { template: '<div><slot /></div>' },
        // No `emits` and no `$emit`: the toggle is bound with `@click.stop`,
        // which needs a real event object, so the native click has to fall
        // through to the root button.
        NextButton: { template: '<button />' },
        // Mirrors the real DropdownMenu contract: each item carries its own
        // `action`, which is what paints the destructive entry red.
        DropdownMenu: {
          props: { menuItems: { type: Array, default: () => [] } },
          template: `<ul>
            <li
              v-for="i in menuItems"
              :key="i.value"
              :data-value="i.value"
              :data-action="i.action"
              @click="$emit('action', i)"
            >{{ i.label }}</li>
          </ul>`,
        },
      },
    },
  });

const openMenu = async wrapper => {
  await wrapper.find('button').trigger('click');
  return wrapper;
};

const values = wrapper =>
  wrapper.findAll('li').map(li => li.attributes('data-value'));

// Pedido: o card mostrava so a inicial do responsavel, nunca a foto dele -
// o Avatar real precisa receber o `thumbnail` do agente, nao so o nome.
describe('TicketCard assignee avatar', () => {
  const agents = [
    {
      id: 7,
      name: 'Guilherme Vasconcelos',
      thumbnail: 'https://cdn.example.com/guilherme.png',
    },
  ];

  it('passes the assignee photo to the Avatar instead of only the initial', () => {
    const wrapper = mountCard({
      ticket: ticket({ assignee_id: 7 }),
      agents,
    });

    const avatar = wrapper.findComponent(Avatar);
    expect(avatar.props('name')).toBe('Guilherme Vasconcelos');
    expect(avatar.props('src')).toBe('https://cdn.example.com/guilherme.png');
  });

  it('still shows the Avatar (falling back to the initial) when the agent has no photo', () => {
    const wrapper = mountCard({
      ticket: ticket({ assignee_id: 7 }),
      agents: [{ id: 7, name: 'Guilherme Vasconcelos', thumbnail: '' }],
    });

    expect(wrapper.findComponent(Avatar).props('src')).toBe('');
  });

  it('shows nothing when the ticket has no assignee', () => {
    const wrapper = mountCard({
      ticket: ticket({ assignee_id: null }),
      agents,
    });

    expect(wrapper.findComponent(Avatar).exists()).toBe(false);
  });
});

describe('TicketCard menu', () => {
  it('stays closed until the menu button is clicked', () => {
    expect(mountCard().find('ul').exists()).toBe(false);
  });

  it('offers exactly the six operational actions, in order', async () => {
    const wrapper = await openMenu(mountCard());

    expect(values(wrapper)).toEqual([
      'assignToMe',
      'sendCommunication',
      'merge',
      'createChild',
      'transfer',
      'close',
    ]);
  });

  // Cancelar so' aparece para administrador (o servidor recusa o resto), no
  // fim do menu, e so' em ticket aberto.
  it('offers cancel to an administrator only, as a destructive entry', async () => {
    const admin = await openMenu(mountCard({}, 'administrator'));
    expect(values(admin)).toContain('cancel');
    expect(admin.find('[data-value="cancel"]').attributes('data-action')).toBe(
      'delete'
    );

    const agent = await openMenu(mountCard({}, 'agent'));
    expect(values(agent)).not.toContain('cancel');
  });

  it('offers cancel to a custom role that has the cancel permission', async () => {
    const user = permissions => ({
      accounts: [{ id: 1, permissions, custom_role_id: 5 }],
    });
    const withPermission = await openMenu(
      mountCard({}, 'custom_role', {
        getCurrentUser: user(['ticket_manage', 'ticket_cancel', 'custom_role']),
        getCurrentAccountId: 1,
      })
    );
    expect(values(withPermission)).toContain('cancel');

    const without = await openMenu(
      mountCard({}, 'custom_role', {
        getCurrentUser: user(['ticket_manage', 'custom_role']),
        getCurrentAccountId: 1,
      })
    );
    expect(values(without)).not.toContain('cancel');
  });

  it('does not offer cancel on a ticket that is no longer open', async () => {
    const wrapper = await openMenu(
      mountCard({ ticket: ticket({ status: 'closed' }) }, 'administrator')
    );
    expect(values(wrapper)).not.toContain('cancel');
  });

  // Editing happens inside the ticket, closing is what ends an attendance, and
  // clicking the card already opens it.
  it('no longer offers open, edit or resolve', async () => {
    const items = values(await openMenu(mountCard()));

    ['open', 'edit', 'resolve'].forEach(gone =>
      expect(items).not.toContain(gone)
    );
  });

  // `action: 'delete'` is what DropdownMenu paints in ruby.
  it('marks closing as the destructive entry, at the end', async () => {
    const wrapper = await openMenu(mountCard());
    const entries = wrapper.findAll('li');

    expect(entries.at(-1).attributes('data-value')).toBe('close');
    expect(entries.at(-1).attributes('data-action')).toBe('delete');
  });

  it('names the action and the ticket in one event', async () => {
    const wrapper = await openMenu(mountCard());

    await wrapper.find('[data-value="transfer"]').trigger('click');

    expect(wrapper.emitted('menuAction')).toEqual([
      [{ action: 'transfer', ticket: ticket() }],
    ]);
  });

  it('closes the menu after choosing', async () => {
    const wrapper = await openMenu(mountCard());

    await wrapper.find('[data-value="merge"]').trigger('click');

    expect(wrapper.find('ul').exists()).toBe(false);
  });

  // A terminal ticket is off the operational board; reopening is all that is
  // left to do with it.
  describe('a ticket that is no longer open', () => {
    ['resolved', 'closed', 'cancelled'].forEach(status => {
      it(`offers only reopen when ${status}`, async () => {
        const wrapper = await openMenu(
          mountCard({ ticket: ticket({ status }) })
        );

        expect(values(wrapper)).toEqual(['reopen']);
      });
    });
  });
});

describe('TicketCard - atendimento por telefone', () => {
  const badge = wrapper => wrapper.find('[data-testid="phone-call-badge"]');

  it('mostra o selo de ligacao quando o ticket e de atendimento por telefone', () => {
    const wrapper = mountCard({ ticket: ticket({ phone_call: true }) });

    expect(badge(wrapper).exists()).toBe(true);
    expect(badge(wrapper).text()).toContain('TICKET.PHONE_CALL.BADGE');
  });

  it('nao mostra o selo em ticket comum', () => {
    expect(badge(mountCard()).exists()).toBe(false);
    expect(
      badge(mountCard({ ticket: ticket({ phone_call: false }) })).exists()
    ).toBe(false);
  });

  it('o selo tambem aparece no cartao compacto', () => {
    const wrapper = mountCard({
      ticket: ticket({ phone_call: true }),
      compact: true,
    });

    expect(badge(wrapper).exists()).toBe(true);
  });
});

describe('TicketCard compacto', () => {
  const comSprint = () =>
    ticket({ sprint_name: 'Sprint 7', due_date: '2099-01-02T10:00:00Z' });

  it('o cartao cheio continua mostrando a sprint e o selo de status', () => {
    const wrapper = mountCard({ ticket: comSprint() });

    expect(wrapper.text()).toContain('Sprint 7');
    expect(
      wrapper.find('woot-label-stub[label="TICKET.STATUS.OPEN"]').exists()
    ).toBe(true);
    expect(wrapper.find('p.line-clamp-2').exists()).toBe(true);
  });

  it('esconde a sprint e o selo de aberto, e o titulo fica em 2 linhas', () => {
    const wrapper = mountCard({ ticket: comSprint(), compact: true });

    expect(wrapper.text()).not.toContain('Sprint 7');
    expect(
      wrapper.find('woot-label-stub[label="TICKET.STATUS.OPEN"]').exists()
    ).toBe(false);
    expect(wrapper.find('p.line-clamp-2').exists()).toBe(true);
  });

  it('no quadro de titulo completo (Sprint), o titulo compacto ganha 3 linhas', () => {
    const wrapper = mountCard({
      ticket: comSprint(),
      compact: true,
      fullSubject: true,
    });

    expect(wrapper.find('p.line-clamp-3').exists()).toBe(true);
  });

  it('mantem prioridade, prazo e responsavel na linha do rodape', () => {
    const wrapper = mountCard({
      ticket: ticket({ ...comSprint(), assignee_id: 5, conversation_ids: [1] }),
      agents: [{ id: 5, name: 'Ana', thumbnail: '' }],
      compact: true,
    });

    expect(
      wrapper
        .find('woot-label-stub[label="TICKET.FORM.PRIORITY.MEDIUM"]')
        .exists()
    ).toBe(true);
    expect(wrapper.text()).toContain('02/01');
    expect(wrapper.find('[title="Ana"]').exists()).toBe(true);
  });

  describe('selo "filho concluido"', () => {
    const badge = wrapper =>
      wrapper.find('[data-testid="child-completed-badge"]');

    it('aparece no pai aberto quando um filho foi concluido', () => {
      const wrapper = mountCard({
        ticket: ticket({
          child_completed_at: 1,
          child_completed_display_id: 77,
        }),
      });

      expect(badge(wrapper).exists()).toBe(true);
      expect(badge(wrapper).text()).toContain('TICKET.CARD.CHILD_COMPLETED');
    });

    it('aparece tambem no cartao compacto', () => {
      const wrapper = mountCard({
        ticket: ticket({
          child_completed_at: 1,
          child_completed_display_id: 77,
        }),
        compact: true,
      });

      expect(badge(wrapper).exists()).toBe(true);
    });

    it('nao aparece sem filho concluido, nem no pai ja encerrado', () => {
      expect(badge(mountCard({ ticket: ticket() })).exists()).toBe(false);
      expect(
        badge(
          mountCard({
            ticket: ticket({ child_completed_at: 1, status: 'closed' }),
          })
        ).exists()
      ).toBe(false);
    });

    it('clicar da o visto no servidor sem abrir o cartao', async () => {
      const dispatch = vi.fn();
      const wrapper = mount(TicketCard, {
        props: {
          ticket: ticket({
            child_completed_at: 1,
            child_completed_display_id: 77,
          }),
          agents: [],
        },
        global: {
          mocks: {
            $t: key => key,
            $store: { getters: { getCurrentRole: 'agent' }, dispatch },
          },
          stubs: {
            teleport: true,
            Icon: true,
            Avatar: true,
            WootLabel: true,
            NextButton: { template: '<button />' },
            OnClickOutside: { template: '<div><slot /></div>' },
            DropdownMenu: true,
          },
        },
      });

      await badge(wrapper).trigger('click');

      expect(dispatch).toHaveBeenCalledWith(
        'tickets/acknowledgeChildCompleted',
        11
      );
      expect(wrapper.emitted('click')).toBeUndefined();
    });
  });

  it('um ticket impedido continua mostrando o selo de impedimento', () => {
    const wrapper = mountCard({
      ticket: ticket({ blocked: true }),
      compact: true,
    });

    expect(
      wrapper.find('woot-label-stub[label="TICKET.IMPEDIMENT.LABEL"]').exists()
    ).toBe(true);
  });
});

describe('TicketCard: modulos a compilar e DLL', () => {
  it('mostra os modulos ao lado do sprint, e Com DLL quando marcado', () => {
    const wrapper = mountCard({
      ticket: ticket({
        sprint_name: 'Sprint 7',
        compile_modules: ['DS Comercial', 'DS Estoque'],
        compile_dll: true,
      }),
    });

    const text = wrapper.text();
    expect(text).toContain('Sprint 7');
    expect(text).toContain('DS Comercial, DS Estoque');
    expect(text).toContain('TICKET.DEVELOPMENT_FIELDS.COMPILE.WITH_DLL');
  });

  it('sem DLL marcada, nao mostra o selo', () => {
    const wrapper = mountCard({
      ticket: ticket({ sprint_name: 'Sprint 7', compile_modules: ['DS PDV'] }),
    });

    expect(wrapper.text()).toContain('DS PDV');
    expect(wrapper.text()).not.toContain('WITH_DLL');
  });

  it('mostra os modulos mesmo sem sprint (Backlog)', () => {
    const wrapper = mountCard({
      ticket: ticket({ compile_modules: ['DS Fiscal'] }),
    });

    expect(wrapper.text()).toContain('DS Fiscal');
  });

  it('ticket sem sprint, modulos nem DLL nao ganha a linha', () => {
    const wrapper = mountCard({ ticket: ticket({ compile_modules: [] }) });

    expect(wrapper.text()).not.toContain('WITH_DLL');
    expect(wrapper.find('[title="DS Fiscal"]').exists()).toBe(false);
  });

  it('no card compacto mostra modulos e DLL, mesmo sem sprint, e esconde o sprint', () => {
    const wrapper = mountCard({
      ticket: ticket({
        sprint_name: 'Sprint 7',
        compile_modules: ['DS Comercial'],
        compile_dll: true,
      }),
      compact: true,
    });

    expect(wrapper.text()).toContain('DS Comercial');
    expect(wrapper.text()).toContain('WITH_DLL');
    expect(wrapper.text()).not.toContain('Sprint 7');
  });

  it('no compacto, so DLL marcada (sem modulos nem sprint) tambem aparece', () => {
    const wrapper = mountCard({
      ticket: ticket({ compile_dll: true }),
      compact: true,
    });

    expect(wrapper.text()).toContain('WITH_DLL');
  });

  it('o botao do meio emite o clique para abrir numa aba', async () => {
    const wrapper = mountCard();

    await wrapper.trigger('auxclick', { button: 2 });
    expect(wrapper.emitted('click')).toBeUndefined();

    await wrapper.trigger('auxclick', { button: 1 });
    expect(wrapper.emitted('click')).toHaveLength(1);
  });
});
