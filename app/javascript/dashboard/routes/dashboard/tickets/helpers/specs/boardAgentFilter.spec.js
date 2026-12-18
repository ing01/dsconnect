import {
  agentFilterSettings,
  agentsWithTickets,
  keepCurrentMembers,
  readAgentFilter,
  readSavedAgentFilter,
  sortAgentsMeFirst,
  writeAgentFilter,
} from '../boardAgentFilter';

describe('boardAgentFilter (o filtro de agente do Kanban sobrevive a troca de aba)', () => {
  beforeEach(() => window.localStorage.clear());

  it('guarda e devolve os agentes filtrados, por conta e por Mesa', () => {
    writeAgentFilter(1, 10, [5, 7]);

    expect(readAgentFilter(1, 10)).toEqual([5, 7]);
    expect(readAgentFilter(1, 11)).toEqual([]);
    expect(readAgentFilter(2, 10)).toEqual([]);
  });

  it('lista vazia apaga o registro (voltar a todos)', () => {
    writeAgentFilter(1, 10, [5]);

    writeAgentFilter(1, 10, []);

    expect(readAgentFilter(1, 10)).toEqual([]);
    expect(
      window.localStorage.getItem('ticket-kanban-agent-filter::1::10')
    ).toBeNull();
  });

  it('ignora um registro estragado', () => {
    window.localStorage.setItem('ticket-kanban-agent-filter::1::10', '"texto"');
    expect(readAgentFilter(1, 10)).toEqual([]);

    window.localStorage.setItem(
      'ticket-kanban-agent-filter::1::10',
      '[5,"x",-1,null,7]'
    );
    expect(readAgentFilter(1, 10)).toEqual([5, 7]);
  });
});

describe('keepCurrentMembers', () => {
  it('tira do filtro quem saiu da Mesa e mantem quem continua', () => {
    expect(keepCurrentMembers([5, 7, 9], [{ id: 5 }, { id: 9 }])).toEqual([
      5, 9,
    ]);
  });
});

describe('Sem responsavel no filtro guardado', () => {
  beforeEach(() => window.localStorage.clear());

  it('guarda e devolve o valor reservado junto dos agentes', () => {
    writeAgentFilter(1, 10, [0, 5]);

    expect(readAgentFilter(1, 10)).toEqual([0, 5]);
  });

  it('nao o tira do filtro quando a Mesa muda de membros', () => {
    expect(keepCurrentMembers([0, 5, 9], [{ id: 9 }])).toEqual([0, 9]);
  });
});

describe('filtro guardado nas preferencias da pessoa', () => {
  beforeEach(() => window.localStorage.clear());

  it('devolve o filtro do servidor, mesmo com o navegador vazio', () => {
    const settings = { ticket_kanban_agent_filters: { '1::10': [5, 0] } };

    expect(readSavedAgentFilter(settings, 1, 10)).toEqual([5, 0]);
    expect(readSavedAgentFilter(settings, 1, 11)).toEqual([]);
  });

  it('sem nada no servidor, usa o do navegador', () => {
    writeAgentFilter(1, 10, [7]);

    expect(readSavedAgentFilter({}, 1, 10)).toEqual([7]);
    expect(readSavedAgentFilter(undefined, 1, 10)).toEqual([7]);
  });

  it('monta o mapa inteiro, sem perder as outras Mesas', () => {
    const settings = { ticket_kanban_agent_filters: { '1::11': [3] } };

    expect(agentFilterSettings(settings, 1, 10, [5])).toEqual({
      ticket_kanban_agent_filters: { '1::11': [3], '1::10': [5] },
    });
  });

  it('lista vazia tira so a Mesa, e nao mexe nas preferencias recebidas', () => {
    const settings = {
      ticket_kanban_agent_filters: { '1::10': [5], '1::11': [3] },
    };

    expect(agentFilterSettings(settings, 1, 10, [])).toEqual({
      ticket_kanban_agent_filters: { '1::11': [3] },
    });
    expect(settings.ticket_kanban_agent_filters['1::10']).toEqual([5]);
  });
});

describe('sortAgentsMeFirst', () => {
  const agents = [
    { id: 3, name: 'Paulo Anjos' },
    { id: 1, name: 'Lucas Peratelli' },
    { id: 2, name: 'álvaro Dias' },
    { id: 9, name: 'Zélia' },
  ];

  it('poe a pessoa logada primeiro e os demais por nome', () => {
    expect(sortAgentsMeFirst(agents, 9).map(agent => agent.id)).toEqual([
      9, 2, 1, 3,
    ]);
  });

  it('sem a pessoa na lista, so ordena por nome, sem alterar a original', () => {
    expect(sortAgentsMeFirst(agents, 99).map(agent => agent.id)).toEqual([
      2, 1, 3, 9,
    ]);
    expect(agents[0].id).toBe(3);
    expect(sortAgentsMeFirst(undefined, 1)).toEqual([]);
  });
});

describe('agentsWithTickets', () => {
  const agents = [{ id: 1 }, { id: 2 }, { id: 3 }];
  const board = {
    ticket_columns: [
      { tickets: [{ assignee_id: 2 }, { assignee_id: null }] },
      { hidden: true, tickets: [{ assignee_id: 3 }] },
    ],
  };

  it('keeps only members with a ticket on a visible column', () => {
    expect(agentsWithTickets(agents, board)).toEqual([{ id: 2 }]);
  });

  it('keeps a selected member without tickets so it can be unselected', () => {
    expect(agentsWithTickets(agents, board, [1])).toEqual([
      { id: 1 },
      { id: 2 },
    ]);
  });

  it('is empty while the board is not loaded', () => {
    expect(agentsWithTickets(agents, null)).toEqual([]);
  });
});
