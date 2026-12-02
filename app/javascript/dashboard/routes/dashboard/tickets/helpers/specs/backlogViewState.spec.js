import {
  backlogViewSettings,
  emptyBacklogView,
  readBacklogView,
  sanitizeBacklogView,
  SERVER_KEY,
  writeBacklogView,
} from '../backlogViewState';

const view = (extra = {}) => ({
  ...emptyBacklogView(),
  viewMode: 'board',
  assigneeIds: [5, 0],
  priority: 'high',
  columnId: 12,
  categoryId: 3,
  hideWithoutParent: true,
  boardSprintId: 40,
  ...extra,
});

describe('backlogViewState', () => {
  beforeEach(() => window.localStorage.clear());

  it('guarda e devolve o estado, por conta e por Mesa', () => {
    writeBacklogView(1, 10, view());

    expect(readBacklogView({}, 1, 10)).toEqual(view());
    expect(readBacklogView({}, 1, 11)).toEqual(emptyBacklogView());
    expect(readBacklogView({}, 2, 10)).toEqual(emptyBacklogView());
  });

  it('o estado padrao apaga o registro', () => {
    writeBacklogView(1, 10, view());

    writeBacklogView(1, 10, emptyBacklogView());

    expect(
      window.localStorage.getItem('ticket-backlog-view::1::10')
    ).toBeNull();
  });

  it('o do servidor vale mesmo com o navegador vazio, e vence o do navegador', () => {
    const settings = { [SERVER_KEY]: { '1::10': view({ priority: 'low' }) } };
    writeBacklogView(1, 10, view({ priority: 'urgent' }));

    expect(readBacklogView(settings, 1, 10).priority).toBe('low');
    expect(readBacklogView(settings, 1, 11)).toEqual(emptyBacklogView());
  });

  it('ignora o que a tela nao entende', () => {
    expect(
      sanitizeBacklogView({
        viewMode: 'outra',
        assigneeIds: [5, 'x', -1, null, 7],
        priority: 'enorme',
        columnId: '12',
        categoryId: 0,
        hideWithoutParent: 'sim',
        boardSprintId: 1.5,
      })
    ).toEqual({ ...emptyBacklogView(), assigneeIds: [5, 7] });
    expect(sanitizeBacklogView('texto')).toEqual(emptyBacklogView());
    expect(sanitizeBacklogView(null)).toEqual(emptyBacklogView());
  });

  it('um registro estragado no navegador volta ao padrao', () => {
    window.localStorage.setItem('ticket-backlog-view::1::10', '"texto"');

    expect(readBacklogView({}, 1, 10)).toEqual(emptyBacklogView());
  });

  describe('backlogViewSettings', () => {
    it('monta o mapa inteiro, sem perder as outras Mesas', () => {
      const settings = { [SERVER_KEY]: { '1::11': view({ priority: 'low' }) } };

      const patch = backlogViewSettings(settings, 1, 10, view());

      expect(patch[SERVER_KEY]['1::11'].priority).toBe('low');
      expect(patch[SERVER_KEY]['1::10']).toEqual(view());
    });

    it('o padrao tira so a Mesa, e nao altera as preferencias recebidas', () => {
      const settings = { [SERVER_KEY]: { '1::10': view(), '1::11': view() } };

      const patch = backlogViewSettings(settings, 1, 10, emptyBacklogView());

      expect(Object.keys(patch[SERVER_KEY])).toEqual(['1::11']);
      expect(Object.keys(settings[SERVER_KEY])).toHaveLength(2);
    });

    it('nada mudou, nada a gravar', () => {
      const settings = { [SERVER_KEY]: { '1::10': view() } };

      expect(backlogViewSettings(settings, 1, 10, view())).toBeNull();
      expect(backlogViewSettings({}, 1, 10, emptyBacklogView())).toBeNull();
    });
  });
});
