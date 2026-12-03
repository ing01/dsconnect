import { nextTick } from 'vue';
import { actions, mutations } from '../../ticketColumns';
import { actions as ticketActions } from '../../tickets';
import types from '../../../mutation-types';
import TicketsAPI from '../../../../api/tickets';
import {
  answerModuleVersion,
  modulePrompt,
  needsModuleVersion,
} from '../../../utils/moduleVersionPrompt';

vi.mock('../../../../api/tickets', () => ({
  default: { move: vi.fn(), show: vi.fn() },
}));

const DEV_TEAM = { id: 7, development_module_enabled: true };
const PLAIN_TEAM = { id: 8, development_module_enabled: false };

const makeState = () => ({
  records: {
    7: {
      id: 7,
      ticket_columns: [
        {
          id: 10,
          kind: 'normal',
          tickets: [
            { id: 1, team_id: 7, parent_id: 99, ticket_column_id: 10 },
            { id: 2, team_id: 7, parent_id: null, ticket_column_id: 10 },
          ],
        },
        { id: 11, kind: 'completed', tickets: [] },
        { id: 12, kind: 'normal', tickets: [] },
      ],
    },
  },
});

const rootGetters = {
  'teams/getTeam': id => (id === 7 ? DEV_TEAM : PLAIN_TEAM),
};

const move = (state, payload, commit) =>
  actions.moveTicket(
    {
      commit: commit || ((type, data) => mutations[type](state, data)),
      state,
      rootGetters,
    },
    payload
  );

const columnOf = (state, id) =>
  state.records[7].ticket_columns.find(column =>
    column.tickets.some(ticket => ticket.id === id)
  ).id;

describe('modulo e versao ao finalizar o ticket filho', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    TicketsAPI.move.mockResolvedValue({ data: { id: 1 } });
    answerModuleVersion(null);
  });

  describe('needsModuleVersion', () => {
    const column = { id: 11, kind: 'completed' };

    it('so o filho de uma Mesa de Desenvolvimento indo para o Finalizado', () => {
      const child = { parent_id: 5, ticket_column_id: 10 };

      expect(needsModuleVersion(child, column, DEV_TEAM)).toBe(true);
      expect(
        needsModuleVersion({ ...child, parent_id: null }, column, DEV_TEAM)
      ).toBe(false);
      expect(needsModuleVersion(child, column, PLAIN_TEAM)).toBe(false);
      expect(
        needsModuleVersion(child, { id: 12, kind: 'normal' }, DEV_TEAM)
      ).toBe(false);
    });

    it('nao pede se o ticket ja esta nesse Estagio', () => {
      expect(
        needsModuleVersion(
          { parent_id: 5, ticket_column_id: 11 },
          column,
          DEV_TEAM
        )
      ).toBe(false);
    });
  });

  describe('arrastar no quadro', () => {
    it('pede a versao, e a manda junto do movimento', async () => {
      const state = makeState();

      const promise = move(state, { id: 1, ticketColumnId: 11, position: 0 });
      await nextTick();
      expect(modulePrompt.isOpen).toBe(true);
      expect(TicketsAPI.move).not.toHaveBeenCalled();

      answerModuleVersion('DS Vendas: 2026.12.3');
      await promise;

      expect(TicketsAPI.move).toHaveBeenCalledWith(1, {
        ticketColumnId: 11,
        position: 0,
        moduleVersion: 'DS Vendas: 2026.12.3',
      });
      expect(modulePrompt.isOpen).toBe(false);
    });

    it('desistir devolve o cartao ao lugar, nao chama o servidor e sinaliza a desistencia', async () => {
      const state = makeState();

      const promise = move(state, { id: 1, ticketColumnId: 11, position: 0 });
      await nextTick();
      answerModuleVersion(null);

      await expect(promise).rejects.toMatchObject({ cancelled: true });
      expect(TicketsAPI.move).not.toHaveBeenCalled();
      expect(columnOf(state, 1)).toBe(10);
    });

    it.each([
      ['um ticket sem pai', 2, 11],
      ['um Estagio comum', 1, 12],
    ])('nao pede para %s', async (_name, id, columnId) => {
      const state = makeState();

      await move(state, { id, ticketColumnId: columnId, position: 0 });

      expect(modulePrompt.isOpen).toBe(false);
      expect(TicketsAPI.move).toHaveBeenCalledWith(id, {
        ticketColumnId: columnId,
        position: 0,
        moduleVersion: undefined,
      });
    });
  });

  describe('opcional e sem o quadro carregado', () => {
    it('em branco, move sem mandar versao', async () => {
      const state = makeState();
      const promise = move(state, { id: 1, ticketColumnId: 11, position: 0 });
      await nextTick();

      answerModuleVersion('');
      await promise;

      expect(TicketsAPI.move).toHaveBeenCalledWith(1, {
        ticketColumnId: 11,
        position: 0,
        moduleVersion: undefined,
      });
    });

    const fromList = () =>
      actions.moveTicket(
        {
          commit: vi.fn(),
          state: { records: {} },
          rootGetters,
          getters: { getColumns: () => [{ id: 11, kind: 'completed' }] },
        },
        { id: 1, ticketColumnId: 11 }
      );

    it('na lista do Backlog, busca o ticket e pergunta', async () => {
      TicketsAPI.show.mockResolvedValue({
        data: { id: 1, team_id: 7, parent_id: 99, ticket_column_id: 10 },
      });

      const promise = fromList();
      await vi.waitFor(() => expect(modulePrompt.isOpen).toBe(true));
      answerModuleVersion('X: 1');
      await promise;

      expect(TicketsAPI.move).toHaveBeenCalledWith(1, {
        ticketColumnId: 11,
        position: undefined,
        moduleVersion: 'X: 1',
      });
    });

    it('se a busca do ticket falhar, move assim mesmo', async () => {
      TicketsAPI.show.mockRejectedValue(new Error('500'));

      await fromList();

      expect(modulePrompt.isOpen).toBe(false);
      expect(TicketsAPI.move).toHaveBeenCalledTimes(1);
    });
  });

  describe('pela tela do ticket', () => {
    const detail = ticket => ({
      commit: vi.fn(),
      getters: { getTicket: () => ticket },
      rootGetters: {
        'teams/getTeam': () => DEV_TEAM,
        'ticketColumns/getColumns': () => [
          { id: 11, kind: 'completed' },
          { id: 12, kind: 'normal' },
        ],
      },
    });

    it('pede a versao e a manda', async () => {
      const promise = ticketActions.moveTicket(
        detail({ id: 1, team_id: 7, parent_id: 99, ticket_column_id: 10 }),
        { id: 1, ticketColumnId: 11 }
      );
      await nextTick();
      expect(modulePrompt.isOpen).toBe(true);

      answerModuleVersion('Financas: 5.1');
      await promise;

      expect(TicketsAPI.move).toHaveBeenCalledWith(1, {
        ticketColumnId: 11,
        position: undefined,
        moduleVersion: 'Financas: 5.1',
      });
    });

    it('desistir nao muda o ticket', async () => {
      const promise = ticketActions.moveTicket(
        detail({ id: 1, team_id: 7, parent_id: 99, ticket_column_id: 10 }),
        { id: 1, ticketColumnId: 11 }
      );
      await nextTick();
      answerModuleVersion(null);

      await expect(promise).rejects.toMatchObject({ cancelled: true });
      expect(TicketsAPI.move).not.toHaveBeenCalled();
    });

    it('um Estagio comum segue sem pergunta', async () => {
      await ticketActions.moveTicket(
        detail({ id: 1, team_id: 7, parent_id: 99, ticket_column_id: 10 }),
        { id: 1, ticketColumnId: 12 }
      );

      expect(modulePrompt.isOpen).toBe(false);
      expect(TicketsAPI.move).toHaveBeenCalledTimes(1);
    });
  });
});

describe('mutation types usados', () => {
  it('existem', () => {
    expect(types.MOVE_TICKET_IN_KANBAN_BOARD).toBeDefined();
  });
});
