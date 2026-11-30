import { watch } from 'vue';

// Chama `onChange` quando a lista passa a ser de OUTRO time (ou quando o time da
// rota termina de carregar).
//
// Compara os ids, e nunca o objeto do time: o getter monta um objeto novo a cada
// leitura da lista de times. Observando o objeto, qualquer `teams/get` - a janela
// de fechar o ticket faz um ao abrir - limpava a lista e a conversa aberta, e a
// janela sumia junto antes de a pessoa conseguir finalizar.
export const watchTeamChange = (teamId, activeTeam, onChange) =>
  watch([teamId, () => activeTeam.value?.id], () => onChange());

// O motivo dado pelo servidor para nao mudar o status, ou o aviso geral.
export const statusErrorMessage = (error, t) =>
  error?.response?.data?.error ||
  error?.response?.data?.message ||
  t('CONVERSATION.CHANGE_STATUS_FAILED');
