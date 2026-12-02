import { reactive, computed } from 'vue';
import { mount, flushPromises } from '@vue/test-utils';
import { createStore } from 'vuex';
import BacklogPage from '../BacklogPage.vue';
import { SERVER_KEY, writeBacklogView } from '../../helpers/backlogViewState';

const { holder } = vi.hoisted(() => ({ holder: {} }));

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('vue-router', () => ({
  useRouter: () => ({ push: vi.fn() }),
  useRoute: () => ({ params: { accountId: 1 } }),
}));
vi.mock('../../composables/useBacklog', () => ({
  useBacklog: () => holder.backlog,
}));

const fakeBacklog = (teamId = 10) => {
  const state = reactive({
    selectedTeamId: teamId,
    boardSprintId: null,
    isLoading: false,
    isCreatingSprint: false,
    backlogTickets: [],
    ticketsBySprint: {},
  });
  return {
    devTeams: computed(() => [{ id: 10, name: 'Desenvolvimento' }]),
    sprints: computed(() => [
      { id: 40, name: 'S1', starts_on: '1', ends_on: '2' },
    ]),
    board: computed(() => null),
    mesaAgents: computed(() => [
      { id: 5, name: 'Ana' },
      { id: 7, name: 'Bia' },
    ]),
    columns: computed(() => [{ id: 12, name: 'Teste' }]),
    categories: computed(() => [{ id: 3, name: 'Erro' }]),
    state,
    selectTeam: id => {
      state.selectedTeamId = id;
    },
    selectBoardSprint: id => {
      state.boardSprintId = id;
    },
    createSprint: vi.fn(),
    moveTicketToSprint: vi.fn(),
    moveTicketToColumn: vi.fn(),
    moveTicketInBoard: vi.fn(),
    concludeSprint: vi.fn(),
    ensureBoardLoaded: vi.fn(),
    bulkUpdateTickets: vi.fn(),
    bulkMoveToColumn: vi.fn(),
    reload: vi.fn(),
  };
};

const mountPage = (uiSettings = {}) => {
  const dispatch = vi.fn();
  const store = createStore({
    getters: {
      getUISettings: () => uiSettings,
      getCurrentAccountId: () => 1,
    },
    actions: { updateUISettings: (_ctx, payload) => dispatch(payload) },
  });
  const wrapper = mount(BacklogPage, {
    global: {
      plugins: [store],
      directives: { tooltip: {} },
      stubs: {
        TicketMesaSelector: true,
        TicketAvatarFilterRow: {
          name: 'TicketAvatarFilterRow',
          props: ['selectedAgentIds'],
          template: '<div data-testid="agents" :data-ids="selectedAgentIds" />',
        },
        TicketSelect: true,
        TicketBoard: true,
        Checkbox: true,
        TicketCreateDialog: true,
        BacklogBucket: true,
        BacklogBulkActionsBar: true,
        BacklogBulkEditDialog: true,
        NextButton: true,
        ConfirmButton: true,
        PageLoader: true,
      },
    },
  });
  return { wrapper, dispatch, store };
};

describe('Backlog: o estado fica guardado', () => {
  beforeEach(() => {
    window.localStorage.clear();
    holder.backlog = fakeBacklog();
  });

  it('abre como estava guardado no servidor: filtros, aba e Sprint do quadro', async () => {
    const saved = {
      viewMode: 'board',
      assigneeIds: [5, 0],
      priority: 'high',
      columnId: 12,
      categoryId: 3,
      hideWithoutParent: true,
      boardSprintId: 40,
    };

    const { wrapper } = mountPage({ [SERVER_KEY]: { '1::10': saved } });
    await flushPromises();

    expect(wrapper.find('[data-testid="agents"]').attributes('data-ids')).toBe(
      '5,0'
    );
    expect(holder.backlog.state.boardSprintId).toBe(40);
    // Abriu direto no Sprint ativo: o quadro precisa ser buscado.
    expect(holder.backlog.ensureBoardLoaded).toHaveBeenCalled();
  });

  it('com o servidor vazio, usa o do navegador', async () => {
    writeBacklogView(1, 10, {
      viewMode: 'backlog',
      assigneeIds: [7],
      priority: '',
      columnId: null,
      categoryId: null,
      hideWithoutParent: false,
      boardSprintId: null,
    });

    const { wrapper } = mountPage();
    await flushPromises();

    expect(wrapper.find('[data-testid="agents"]').attributes('data-ids')).toBe(
      '7'
    );
  });

  it('guarda no navegador e no servidor ao filtrar', async () => {
    const { wrapper, dispatch } = mountPage();
    await flushPromises();

    wrapper
      .findComponent({ name: 'TicketAvatarFilterRow' })
      .vm.$emit('select', [5]);
    await flushPromises();

    expect(
      JSON.parse(window.localStorage.getItem('ticket-backlog-view::1::10'))
        .assigneeIds
    ).toEqual([5]);
    expect(dispatch).toHaveBeenCalledWith({
      [SERVER_KEY]: expect.objectContaining({
        '1::10': expect.objectContaining({ assigneeIds: [5] }),
      }),
    });
  });

  it('tira do filtro o Estagio que nao existe mais na Mesa', async () => {
    const { wrapper } = mountPage({
      [SERVER_KEY]: {
        '1::10': { columnId: 99, categoryId: 77, assigneeIds: [8] },
      },
    });
    await flushPromises();

    expect(wrapper.find('[data-testid="agents"]').attributes('data-ids')).toBe(
      ''
    );
    expect(
      JSON.parse(window.localStorage.getItem('ticket-backlog-view::1::10'))
    ).toBeNull();
  });
});
