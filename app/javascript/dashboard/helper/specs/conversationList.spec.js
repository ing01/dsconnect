import { computed, nextTick, ref } from 'vue';
import { createStore } from 'vuex';
import teams from 'dashboard/store/modules/teams';
import { statusErrorMessage, watchTeamChange } from '../conversationList';

// A loja de times de verdade: e' o getter dela que devolve um objeto novo a cada
// leitura, a origem do defeito.
const montar = (inicial = 1) => {
  const store = createStore({
    modules: {
      teams: { ...teams, state: { records: {}, uiFlags: {} } },
    },
  });
  const carregar = () => {
    store.commit('teams/CLEAR_TEAMS');
    store.commit('teams/SET_TEAMS', [
      { id: 1, name: 'suporte' },
      { id: 2, name: 'comercial' },
    ]);
  };
  const teamId = ref(inicial);
  const activeTeam = computed(() =>
    teamId.value ? store.getters['teams/getTeam'](teamId.value) : {}
  );
  const recarregar = vi.fn();
  watchTeamChange(() => teamId.value, activeTeam, recarregar);
  return { teamId, activeTeam, recarregar, carregar };
};

describe('watchTeamChange', () => {
  it('buscar os times de novo nao recarrega a lista', async () => {
    const { recarregar, carregar, activeTeam } = montar();
    carregar();
    await nextTick();
    recarregar.mockClear();
    const antes = activeTeam.value;

    carregar();
    await nextTick();

    // O objeto e' outro, mas o time e' o mesmo.
    expect(activeTeam.value).not.toBe(antes);
    expect(recarregar).not.toHaveBeenCalled();
  });

  it('recarrega quando o time da rota termina de carregar', async () => {
    const { recarregar, carregar } = montar();

    carregar();
    await nextTick();

    expect(recarregar).toHaveBeenCalledTimes(1);
  });

  it('recarrega ao trocar de time e ao sair da tela de times', async () => {
    const { teamId, recarregar, carregar } = montar();
    carregar();
    await nextTick();
    recarregar.mockClear();

    teamId.value = 2;
    await nextTick();
    teamId.value = 0;
    await nextTick();

    expect(recarregar).toHaveBeenCalledTimes(2);
  });

  it('recarrega ao trocar de time antes de os times chegarem', async () => {
    const { teamId, recarregar } = montar();

    teamId.value = 2;
    await nextTick();

    expect(recarregar).toHaveBeenCalledTimes(1);
  });
});

describe('statusErrorMessage', () => {
  const t = key => key;

  it.each([
    [{ response: { data: { error: 'sem permissao' } } }, 'sem permissao'],
    [{ response: { data: { message: 'campo invalido' } } }, 'campo invalido'],
    [new Error('offline'), 'CONVERSATION.CHANGE_STATUS_FAILED'],
  ])('diz o motivo quando houver', (error, esperado) => {
    expect(statusErrorMessage(error, t)).toBe(esperado);
  });
});
