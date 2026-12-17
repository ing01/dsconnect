import {
  onActivated,
  onBeforeUnmount,
  onDeactivated,
  onMounted,
  ref,
  toValue,
  watch,
} from 'vue';
import TicketsAPI from 'dashboard/api/tickets';
import { useEmitter } from 'dashboard/composables/emitter';
import { BUS_EVENTS } from 'shared/constants/busEvents';

export const VIEWERS_HEARTBEAT_MS = 30000;

// Quem esta com o ticket aberto agora. So conta a tela VISIVEL: aba em segundo
// plano sai da lista. Entradas e saidas chegam pelo tempo real; o aviso a cada
// 30s renova a presenca e tira quem sumiu sem avisar.
export function useTicketViewers(ticketId) {
  const viewers = ref([]);
  let joinedId = null;
  let timer = null;
  let isOnScreen = false;

  const beat = async () => {
    const id = joinedId;
    try {
      const { data } = await TicketsAPI.startViewing(id);
      if (joinedId === id) viewers.value = data.payload || [];
    } catch {
      // Enfeite da tela: uma falha aqui nao incomoda ninguem.
    }
  };

  const leave = () => {
    clearInterval(timer);
    viewers.value = [];
    if (!joinedId) return;

    TicketsAPI.stopViewing(joinedId)?.catch(() => {});
    joinedId = null;
  };

  const join = () => {
    leave();
    const id = toValue(ticketId);
    if (!isOnScreen || !id || document.hidden) return;

    joinedId = id;
    beat();
    timer = setInterval(beat, VIEWERS_HEARTBEAT_MS);
  };

  const show = () => {
    if (isOnScreen) return;
    isOnScreen = true;
    join();
  };

  const hide = () => {
    isOnScreen = false;
    leave();
  };

  const onVisibilityChange = () => (document.hidden ? leave() : join());

  watch(() => toValue(ticketId), join);

  useEmitter(BUS_EVENTS.TICKET_VIEWERS_CHANGED, data => {
    if (String(data.ticket_id) === String(joinedId)) {
      viewers.value = data.viewers;
    }
  });

  onMounted(() => {
    document.addEventListener('visibilitychange', onVisibilityChange);
    show();
  });
  // A tela de Tickets fica guardada ao trocar de aba do sistema (KeepAlive).
  onActivated(show);
  onDeactivated(hide);
  onBeforeUnmount(() => {
    document.removeEventListener('visibilitychange', onVisibilityChange);
    hide();
  });

  return { viewers };
}
