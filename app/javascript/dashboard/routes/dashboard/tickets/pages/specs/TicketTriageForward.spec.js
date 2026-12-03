import { mount, flushPromises } from '@vue/test-utils';
import TicketTriagePage from '../TicketTriagePage.vue';
import TicketsAPI from 'dashboard/api/tickets';

const { holder } = vi.hoisted(() => ({ holder: {} }));

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('vue-router', () => ({ useRouter: () => ({ push: vi.fn() }) }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/api/tickets', () => ({
  default: { get: vi.fn(), approveTriage: vi.fn() },
}));
vi.mock('dashboard/composables/store', async () => {
  const { computed } = await import('vue');
  const data = {
    getCurrentAccountId: 1,
    getCurrentUserID: 9,
    'teams/getTeams': [{ id: 2, name: 'Suporte' }],
  };
  return {
    useMapGetter: name => computed(() => data[name]),
    useStore: () => ({
      dispatch: (...args) => holder.dispatch(...args),
      getters: {
        'ticketColumns/getColumns': () => [{ id: 30, name: 'A fazer' }],
        'ticketColumns/getCategories': () => [],
        'teamMembers/getTeamMembers': () => [
          { id: 4, name: 'Ana' },
          { id: 9, name: 'Zeca' },
        ],
      },
    }),
  };
});

const TICKET = {
  id: 7,
  display_id: 38606,
  team_id: 2,
  title: 'Erro na nota',
  description: 'A nota **não** sai.',
  created_at: 1,
};

const mountPage = async (ticket = TICKET) => {
  holder.dispatch = vi.fn(() => Promise.resolve());
  TicketsAPI.get.mockResolvedValue({ data: { payload: [ticket] } });
  TicketsAPI.approveTriage.mockReset();
  TicketsAPI.approveTriage.mockResolvedValue({});

  const wrapper = mount(TicketTriagePage, {
    global: {
      directives: {
        dompurifyHtml: (el, { value }) => {
          el.innerHTML = value;
        },
      },
      stubs: {
        Dialog: {
          emits: ['confirm'],
          methods: { open() {}, close() {} },
          template:
            '<div><slot /><button class="confirmar" @click="$emit(\'confirm\')" /></div>',
        },
        Button: {
          props: ['label'],
          emits: ['click'],
          template:
            '<button type="button" :data-label="label" @click="$emit(\'click\')" />',
        },
        TicketSelect: {
          name: 'TicketSelect',
          props: ['modelValue', 'options'],
          emits: ['update:modelValue'],
          template: '<div />',
        },
        PageLoader: true,
        Icon: true,
        Label: true,
      },
    },
  });
  await flushPromises();
  await wrapper.find('[data-label="TICKET.TRIAGE.APPROVE"]').trigger('click');
  await flushPromises();
  // Na ordem da janela: Mesa, Estagio, Responsavel, Categoria.
  const selects = () => wrapper.findAllComponents({ name: 'TicketSelect' });
  const forward = async () => {
    selects()[1].vm.$emit('update:modelValue', 30);
    await flushPromises();
    await wrapper.findAll('button.confirmar').at(-1).trigger('click');
    await flushPromises();
  };
  return { wrapper, selects, forward };
};

describe('Triagem: encaminhar o chamado', () => {
  it('mostra a descricao formatada', async () => {
    const { wrapper } = await mountPage();

    const box = wrapper.find('[data-testid="triage-description"]');
    expect(box.html()).toContain('<strong>não</strong>');
  });

  it('avisa quando nao ha descricao', async () => {
    const { wrapper } = await mountPage({ ...TICKET, description: '' });

    expect(wrapper.find('[data-testid="triage-description"]').exists()).toBe(
      false
    );
    expect(wrapper.text()).toContain('TICKET.TRIAGE.DIALOG.NO_DESCRIPTION');
  });

  it('oferece os membros da Mesa, com a pessoa logada primeiro', async () => {
    const { selects } = await mountPage();

    expect(selects()[2].props('options')).toEqual([
      { value: 9, label: 'Zeca' },
      { value: 4, label: 'Ana' },
    ]);
    expect(holder.dispatch).toHaveBeenCalledWith('teamMembers/get', {
      teamId: 2,
    });
  });

  it('manda o responsavel escolhido', async () => {
    const { selects, forward } = await mountPage();
    selects()[2].vm.$emit('update:modelValue', 4);

    await forward();

    expect(TicketsAPI.approveTriage).toHaveBeenCalledWith(7, {
      teamId: 2,
      ticketColumnId: 30,
      ticketCategoryId: null,
      assigneeId: 4,
    });
  });

  it('sem responsavel, encaminha assim mesmo', async () => {
    const { forward } = await mountPage();

    await forward();

    expect(TicketsAPI.approveTriage.mock.calls[0][1].assigneeId).toBeNull();
  });
});
