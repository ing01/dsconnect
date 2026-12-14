<script setup>
import {
  computed,
  nextTick,
  onActivated,
  onBeforeUnmount,
  onDeactivated,
  onMounted,
  ref,
  watch,
} from 'vue';
import { useI18n } from 'vue-i18n';
import { useRouter, useRoute } from 'vue-router';
import { useStore, useStoreGetters } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import { frontendURL } from 'dashboard/helper/URLHelper';
import TicketsAPI from 'dashboard/api/tickets';
import Icon from 'dashboard/components-next/icon/Icon.vue';

import ChatSidebar from '../components/ChatSidebar.vue';
import ChatHeader from '../components/ChatHeader.vue';
import ChatMessage from '../components/ChatMessage.vue';
import ChatComposer from '../components/ChatComposer.vue';
import { useFileDrop } from '../composables/useFileDrop';
import NewConversationDialog from '../components/NewConversationDialog.vue';
import CreateChannelDialog from '../components/CreateChannelDialog.vue';
import ManageMembersDialog from '../components/ManageMembersDialog.vue';
import EditChannelDialog from '../components/EditChannelDialog.vue';
import ChannelMembersPanel from '../components/ChannelMembersPanel.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import ImageLightbox from '../components/ImageLightbox.vue';
import {
  continuesBlock,
  dayLabel,
  startsNewDay,
} from '../helpers/messageParser';
import { preloadImages } from '../helpers/preloadImages';
import { useStickToBottom } from '../composables/useStickToBottom';
import PageLoader from 'dashboard/components-next/spinner/PageLoader.vue';
import { useKeepAliveScroll } from '../../tickets/composables/useKeepAliveScroll';

const { t, locale } = useI18n();
const store = useStore();
const getters = useStoreGetters();
const router = useRouter();
const route = useRoute();

const users = computed(() => getters['internalChat/getUsers'].value);
const directs = computed(() => getters['internalChat/getDirects'].value);
const channels = computed(() => getters['internalChat/getChannels'].value);
const currentUserId = computed(
  () => getters['internalChat/getCurrentUserId'].value
);
// Administrador apaga qualquer mensagem, porque responde pelo que fica no Chat da
// empresa. A regra de verdade esta no servidor; isto so decide o que a tela
// oferece.
const isAdministrator = computed(
  () => getters.getCurrentRole?.value === 'administrator'
);

// Sempre NUMERO, nunca texto. O id da sala vem de tres lugares - a barra
// lateral, a criacao de canal/conversa e a query `?room=` da notificacao - e o
// ultimo chega como texto. `getRoomById` compara com `===`, entao "7" nao
// encontrava a sala 7: o clique na notificacao abria o Chat sem abrir a conversa.
const activeRoomId = ref(null);
// No celular a lista e a conversa não dividem a tela: uma substitui a outra.
const showConversationOnMobile = ref(false);
const messageQuery = ref('');
const replyTo = ref(null);
const composerRef = ref(null);
const lightboxAttachment = ref(null);
const scrollerRef = ref(null);
const contentRef = ref(null);
// A conversa fica colada na ultima mensagem: abre nela, acompanha o que chega e so' deixa de
// acompanhar quando a pessoa rola para ler o historico.
const { follow, isFollowing } = useStickToBottom(scrollerRef, contentRef);

// A tela fica guardada ao trocar de aba (ver keepAlivePages): volta com a mesma
// conversa, rolagem e texto. Enquanto esta' guardada ela nao pode agir como se
// estivesse a vista - nem marcar mensagem como lida, nem mexer na rota.
const pageRef = ref(null);
let isOnScreen = true;
useKeepAliveScroll(pageRef);

const newConversationDialog = ref(null);
const editChannelDialog = ref(null);
const deleteDialog = ref(null);
const deleteChannelDialog = ref(null);
// A mensagem que espera confirmacao. Guardada aqui, e nao no dialogo, porque e
// quem apaga - o dialogo so pergunta.
const pendingDelete = ref(null);
// O painel de membros e por sala: abrir um canal e voltar nao deve trazer de
// volta o painel que a pessoa fechou noutro.
const membersOpen = ref(false);
const createChannelDialog = ref(null);
const manageMembersDialog = ref(null);
const showPinnedMessages = ref(false);

const activeRoom = computed(() =>
  activeRoomId.value
    ? getters['internalChat/getRoomById'].value(activeRoomId.value)
    : null
);

// O tipo vem do servidor: canal e conversa privada são o mesmo registro com
// `kind` diferente.
const isChannel = computed(() => activeRoom.value?.kind === 'channel');

const peer = computed(() =>
  isChannel.value || !activeRoom.value
    ? null
    : users.value.find(user => user.id === activeRoom.value.userId)
);

const userFor = id => users.value.find(user => user.id === id);

// Quantas mensagens do fim ainda não foram lidas, para desenhar a régua.
const unreadFrom = ref(0);

const visibleMessages = computed(() => {
  const messages = activeRoom.value?.messages || [];
  if (!messageQuery.value.trim()) return messages;

  const term = messageQuery.value.toLowerCase();
  return messages.filter(message => message.body?.toLowerCase().includes(term));
});

const messageAt = id => activeRoom.value?.messages.find(item => item.id === id);

const pinnedMessages = computed(() =>
  activeRoomId.value
    ? getters['internalChat/getPinnedMessages'].value(activeRoomId.value)
    : []
);

const scrollToBottom = () => {
  nextTick(follow);
};

// A quantos pixels do topo o historico anterior comeca a ser buscado.
const LOAD_OLDER_PX = 80;

// Traz a pagina anterior sem tirar a pessoa do lugar: o que entrou acima e'
// somado a rolagem.
const loadOlder = async () => {
  const roomId = activeRoomId.value;
  const element = scrollerRef.value;
  if (!roomId || !element || !activeRoom.value?.hasMore) return;
  if (activeRoom.value.isLoadingOlder) return;

  const { scrollHeight, scrollTop } = element;
  try {
    await store.dispatch('internalChat/fetchOlderMessages', roomId);
  } catch (error) {
    useAlert(t('INTERNAL_CHAT.LOAD_OLDER_ERROR'));
    return;
  }
  await nextTick();
  if (activeRoomId.value !== roomId) return;

  element.scrollTop = scrollTop + element.scrollHeight - scrollHeight;
};

const onScroll = () => {
  const element = scrollerRef.value;
  if (element.scrollTop > LOAD_OLDER_PX) return;
  // No fim (conversa que cabe inteira, ou recem-aberta) nao e' "subir".
  const fromEnd =
    element.scrollHeight - element.clientHeight - element.scrollTop;
  if (fromEnd <= LOAD_OLDER_PX) return;

  loadOlder();
};

const openRoom = async entrada => {
  const roomId = Number(entrada);
  if (!Number.isFinite(roomId)) return;

  const room = getters['internalChat/getRoomById'].value(roomId);
  unreadFrom.value = room?.unread || 0;

  activeRoomId.value = roomId;
  // O store precisa saber qual sala está aberta para não contar como não lida
  // uma mensagem que chega enquanto ela está à vista.
  if (isOnScreen) store.dispatch('internalChat/setActiveRoom', roomId);
  showConversationOnMobile.value = true;
  messageQuery.value = '';
  replyTo.value = null;

  // O histórico vem do servidor ao abrir a sala, e não junto da lista: assim a
  // primeira tela não carrega toda a conversa de todo mundo. As fixadas saem na
  // mesma hora, em paralelo - não dependem do histórico.
  store.dispatch('internalChat/fetchPinnedMessages', roomId);
  await store.dispatch('internalChat/fetchMessages', roomId);
  // Trocou de sala enquanto o historico vinha: o resto e' da sala que a pessoa
  // deixou, e nao deve marcar lida nem rolar a que esta a vista.
  if (activeRoomId.value !== roomId) return;

  // Saiu da tela enquanto vinha: quem marca como lida e' a volta.
  if (isOnScreen) store.dispatch('internalChat/markRead', roomId);
  showPinnedMessages.value = false;
  scrollToBottom();
};

const startConversation = async userId => {
  const direct = await store.dispatch('internalChat/openDirect', userId);
  await openRoom(direct.id);
  return direct;
};

// A URL acompanha a conversa aberta: e' o caminho que a aba guarda, e o que o F5
// reabre.
// Os observadores ainda rodam uma vez quando a rota ja' e' a de outra tela e a
// saida nao foi avisada.
const isShowing = () =>
  isOnScreen && (!route.name || route.name === 'internal_chat');

const syncRoomInUrl = () => {
  if (!isShowing()) return;

  const room = activeRoomId.value || undefined;
  if (room === undefined && !route.query.room) return;
  if (Number(route.query.room) === room && !route.query.user) return;

  router.replace({ query: room ? { room } : {} });
};

// Abre (ou cria) a conversa direta com a pessoa da query `?user=`. Devolve se abriu: ninguem conversa consigo mesmo, e uma pessoa inexistente nao
// pode deixar a tela sem conversa nenhuma.
const openDirectOfUser = async entrada => {
  const userId = Number(entrada);
  if (!Number.isFinite(userId) || userId === currentUserId.value) return false;

  try {
    await startConversation(userId);
    return true;
  } catch (error) {
    useAlert(t('INTERNAL_CHAT.NEW_CONVERSATION.OPEN_ERROR'));
    return false;
  }
};

// Enquanto a tela monta, um carregamento cobre tudo: antes ela abria vazia - sem
// fotos, sem mensagens - e ia se preenchendo aos poucos.
const isInitializing = ref(true);

// Os agentes da conta são o diretório do Chat - é com eles que se conversa.
onMounted(async () => {
  try {
    // Agentes e salas não dependem um do outro: em paralelo, o tempo é o do mais
    // lento, e não a soma dos dois.
    await Promise.all([
      store
        .dispatch('agents/get')
        .then(() => store.dispatch('internalChat/setDirectory')),
      store.dispatch('internalChat/fetchRooms'),
    ]);

    // Se a pessoa já escolheu uma conversa enquanto isto carregava (a notificação
    // ou um clique), a escolha dela vale: abrir a primeira aqui a jogava de volta e
    // a mensagem seguinte ia para a conversa errada.
    if (!activeRoomId.value) {
      // `?user=` (link "falar com fulano", como o autor de um ticket) abre a
      // conversa direta com a pessoa; se nao der, cai na abertura de sempre.
      const openedByUser = route.query.user
        ? await openDirectOfUser(route.query.user)
        : false;
      const initial =
        route.query.room || directs.value[0]?.id || channels.value[0]?.id;
      if (!openedByUser && initial) await openRoom(initial);
    }

    // As fotos entram antes da tela aparecer, para não surgirem uma a uma.
    await preloadImages(users.value.map(user => user.thumbnail));
  } finally {
    isInitializing.value = false;
  }
});

// A notificacao pode chegar com a tela do Chat JA aberta. Nesse caso o router
// so troca a query, o componente nao remonta e o `onMounted` acima nao roda de
// novo - sem este observador, clicar no aviso nao levava a lugar nenhum.
watch(
  () => route.query.room,
  room => {
    if (!isShowing()) return;
    // O menu abre o Chat sem sala na URL: devolve a que esta' a vista.
    if (!room) {
      if (!route.query.user) syncRoomInUrl();
      return;
    }
    if (Number(room) === activeRoomId.value) return;

    openRoom(room);
  }
);

// Mesma coisa com a tela do Chat ja aberta: o router so troca a query.
watch(
  () => route.query.user,
  user => {
    if (isShowing() && user) openDirectOfUser(user);
  }
);

watch(activeRoomId, () => {
  syncRoomInUrl();
  scrollToBottom();
  // O painel e de um canal: manter aberto ao trocar de sala mostraria os membros
  // de uma sala olhando para outra.
  membersOpen.value = false;
});

// Sair da tela não deixa uma sala marcada como aberta: dali em diante toda
// mensagem que chegar deve contar como não lida.
const leaveScreen = () => {
  isOnScreen = false;
  store.dispatch('internalChat/setActiveRoom', null);
};
onBeforeUnmount(leaveScreen);

let wasFollowing = true;
// O KeepAlive tambem chama `activated` na montagem; so' as voltas interessam.
let hasLeft = false;
onDeactivated(() => {
  hasLeft = true;
  wasFollowing = isFollowing();
  leaveScreen();
  // As janelas ficam fora da tela, no `body`: guardar a tela nao as esconde.
  lightboxAttachment.value = null;
  [
    newConversationDialog,
    createChannelDialog,
    manageMembersDialog,
    editChannelDialog,
    deleteDialog,
    deleteChannelDialog,
  ].forEach(dialog => dialog.value?.close());
});

onActivated(() => {
  if (!hasLeft) return;
  isOnScreen = true;

  // O link que trouxe a pessoa de volta (um aviso, por exemplo) manda.
  const { room, user } = route.query;
  if (user) {
    openDirectOfUser(user);
    return;
  }
  if (room && Number(room) !== activeRoomId.value) {
    openRoom(room);
    return;
  }

  syncRoomInUrl();
  const roomId = activeRoomId.value;
  if (!roomId || !activeRoom.value) return;

  store.dispatch('internalChat/setActiveRoom', roomId);
  // O que chegou enquanto a pessoa estava fora ganha a regua de nao lidas.
  unreadFrom.value = activeRoom.value.unread || 0;
  if (unreadFrom.value) store.dispatch('internalChat/markRead', roomId);
  // Quem estava no fim continua no fim; quem lia o historico fica onde estava.
  // Depois da rolagem ser devolvida (mesmo quadro, registrado antes).
  if (wasFollowing) nextTick(() => requestAnimationFrame(follow));
});

// Arrastar um arquivo do computador para qualquer ponto da conversa anexa na hora,
// como no Discord. Fica de fora a sala somente leitura (nao ha composer).
const { isDragging, onDragEnter, onDragOver, onDragLeave, onDrop } =
  useFileDrop({
    isEnabled: () => !!composerRef.value,
    onFiles: files => composerRef.value?.attachFiles(files),
  });

const send = async ({ onSettled, ...message }) => {
  const roomId = activeRoomId.value;
  try {
    await store.dispatch('internalChat/sendMessage', { roomId, ...message });
  } catch (error) {
    onSettled?.(false);
    useAlert(
      error?.response?.data?.error || t('INTERNAL_CHAT.COMPOSER.SEND_FAILED')
    );
    return;
  }
  onSettled?.(true);
  // Trocou de sala enquanto enviava: o resto e' da que a pessoa deixou.
  if (activeRoomId.value !== roomId) return;

  replyTo.value = null;
  unreadFrom.value = 0;
  scrollToBottom();
};

// Apagar nao tem volta, entao a tela pergunta antes - num dialogo do proprio
// sistema, e nao no `confirm` do navegador, que ignora o tema e aparece colado no
// topo da janela como um aviso de erro. A recusa do servidor continua valendo por
// cima disto.
const askDelete = message => {
  pendingDelete.value = message;
  deleteDialog.value?.open();
};

const confirmDelete = async () => {
  const message = pendingDelete.value;
  pendingDelete.value = null;
  // O `Dialog` emite `confirm` e nao se fecha sozinho - quem o usa fecha. E
  // fecha ANTES de esperar a rede: quem confirmou ja decidiu, e o modal parado
  // esperando a resposta passa a impressao de que o clique nao funcionou. Se a
  // exclusao falhar, o aviso explica e a mensagem continua na lista.
  deleteDialog.value?.close();
  if (!message) return;

  try {
    await store.dispatch('internalChat/deleteMessage', {
      roomId: activeRoomId.value,
      messageId: message.id,
    });
  } catch (error) {
    useAlert(
      error?.response?.data?.error || t('INTERNAL_CHAT.MESSAGE.DELETE_ERROR')
    );
  }
};

const editMessage = async ({ messageId, content }) => {
  try {
    await store.dispatch('internalChat/editMessage', {
      roomId: activeRoomId.value,
      messageId,
      content,
    });
  } catch (error) {
    useAlert(
      error?.response?.data?.error || t('INTERNAL_CHAT.MESSAGE.EDIT_ERROR')
    );
  }
};

const saveChannel = async payload => {
  try {
    await store.dispatch('internalChat/updateChannel', payload);
  } catch (error) {
    useAlert(
      error?.response?.data?.error || t('INTERNAL_CHAT.EDIT_CHANNEL.ERROR')
    );
  }
};

const react = ({ messageId, emoji }) =>
  store.dispatch('internalChat/toggleReaction', {
    roomId: activeRoomId.value,
    messageId,
    emoji,
  });

// Deixa a mensagem como nao lida para responder depois. A sala fecha em seguida:
// continuar com ela aberta a leria de novo na proxima mensagem que chegasse.
const markUnread = async message => {
  try {
    await store.dispatch('internalChat/markMessageUnread', {
      roomId: activeRoomId.value,
      messageId: message.id,
    });
    activeRoomId.value = '';
    showConversationOnMobile.value = false;
    useAlert(t('INTERNAL_CHAT.MESSAGE.MARKED_UNREAD'));
  } catch (error) {
    useAlert(
      error?.response?.data?.error ||
        t('INTERNAL_CHAT.MESSAGE.MARK_UNREAD_ERROR')
    );
  }
};

// Pelo botao direito na lista: a sala toda volta a contar como nao lida. Se era a
// aberta, fecha - ver `markUnread`.
const markRoomUnread = async room => {
  try {
    await store.dispatch('internalChat/markRoomUnread', room.id);
    if (activeRoomId.value === room.id) {
      activeRoomId.value = '';
      showConversationOnMobile.value = false;
    }
    useAlert(t('INTERNAL_CHAT.MESSAGE.MARKED_UNREAD'));
  } catch (error) {
    useAlert(
      error?.response?.data?.error ||
        t('INTERNAL_CHAT.MESSAGE.MARK_UNREAD_ERROR')
    );
  }
};

const togglePin = messageId =>
  store.dispatch('internalChat/togglePin', {
    roomId: activeRoomId.value,
    messageId,
  });

// A sala que espera confirmacao de exclusao: o canal/conversa aberto (menu do
// cabecalho) ou o que recebeu o botao direito na lista, aberto ou nao.
const pendingDeleteRoom = ref(null);
const isDeletingDirect = computed(
  () => pendingDeleteRoom.value?.kind === 'direct'
);

const askDeleteRoom = room => {
  if (!room) return;

  pendingDeleteRoom.value = room;
  deleteChannelDialog.value?.open();
};

const askDeleteChannel = () => askDeleteRoom(activeRoom.value);

const deleteChannel = async () => {
  const room = pendingDeleteRoom.value;
  pendingDeleteRoom.value = null;
  // Fecha antes de esperar a rede, como o dialogo da mensagem.
  deleteChannelDialog.value?.close();
  if (!room) return;

  try {
    await store.dispatch('internalChat/deleteChannel', room.id);
    // Se nao era a sala aberta, a pessoa continua onde estava.
    if (activeRoomId.value !== room.id) return;

    activeRoomId.value = '';
    const next = directs.value[0]?.id || channels.value[0]?.id;
    if (next) await openRoom(next);
  } catch (error) {
    useAlert(
      t(
        room.kind === 'direct'
          ? 'INTERNAL_CHAT.SIDEBAR.DELETE_CONVERSATION_ERROR'
          : 'INTERNAL_CHAT.HEADER.DELETE_CHANNEL_ERROR'
      )
    );
  }
};

const openManageMembers = () =>
  manageMembersDialog.value?.open(activeRoom.value);

const addMember = async userId => {
  try {
    await store.dispatch('internalChat/addMember', {
      roomId: activeRoomId.value,
      userId,
    });
    manageMembersDialog.value?.open(activeRoom.value);
  } catch (error) {
    useAlert(t('INTERNAL_CHAT.MEMBERS.ERROR'));
  }
};

const removeMember = async userId => {
  try {
    await store.dispatch('internalChat/removeMember', {
      roomId: activeRoomId.value,
      userId,
    });
    manageMembersDialog.value?.open(activeRoom.value);
  } catch (error) {
    useAlert(t('INTERNAL_CHAT.MEMBERS.ERROR'));
  }
};

const createChannel = async payload => {
  const channel = await store.dispatch('internalChat/createChannel', payload);
  await openRoom(channel.id);
};

// A referência de Ticket leva ao Ticket de verdade - é a integração que
// justifica o Chat morar dentro da plataforma em vez de fora dela.
//
// O `#35506` escrito na mensagem e o NUMERO do chamado (`display_id`), nao o id
// interno que a rota `/tickets/:id` usa - navegar direto com ele abria OUTRO
// ticket. Esta consulta traduz um no outro, igual a busca do menu lateral.
const openTicket = async displayId => {
  try {
    const { data } = await TicketsAPI.get({
      display_id: displayId,
      per_page: 1,
    });
    const ticket = (data.payload || [])[0];

    if (!ticket) {
      useAlert(t('TICKET.SIDEBAR_SEARCH.NOT_FOUND', { number: displayId }));
      return;
    }

    router.push(
      frontendURL(`accounts/${route.params.accountId}/tickets/${ticket.id}`)
    );
  } catch {
    useAlert(t('TICKET.SIDEBAR_SEARCH.ERROR'));
  }
};

const isGrouped = index =>
  continuesBlock(
    visibleMessages.value[index],
    visibleMessages.value[index - 1]
  );

// A régua de não lidas fica antes da primeira mensagem ainda não vista.
const unreadDividerIndex = computed(() => {
  if (!unreadFrom.value) return -1;

  const index = visibleMessages.value.length - unreadFrom.value;
  return index > 0 ? index : -1;
});
</script>

<template>
  <div ref="pageRef" class="relative flex w-full h-full min-h-0 bg-n-solid-2">
    <!-- Cobre a tela até as salas, a primeira conversa e as fotos chegarem. Fica
         por cima (e não no lugar) para a tela montar por baixo e já ir baixando. -->
    <div
      v-if="isInitializing"
      class="absolute inset-0 z-40 flex items-center justify-center bg-n-solid-1"
      data-testid="internal-chat-loading"
    >
      <PageLoader :message="t('INTERNAL_CHAT.LOADING')" />
    </div>

    <!-- Barra lateral própria do módulo: no celular ela é a tela inteira até
         alguém escolher uma conversa. -->
    <div
      class="w-full md:w-72 lg:w-80 md:shrink-0 h-full min-h-0"
      :class="showConversationOnMobile ? 'hidden md:block' : 'block'"
    >
      <ChatSidebar
        :directs="directs"
        :channels="channels"
        :users="users"
        :active-room-id="activeRoomId"
        :can-edit="isAdministrator"
        @select="openRoom"
        @new-conversation="newConversationDialog?.open()"
        @create-channel="createChannelDialog?.open()"
        @edit-channel="channel => editChannelDialog?.open(channel)"
        @delete-room="askDeleteRoom"
        @mark-unread="markRoomUnread"
      />
    </div>

    <section
      class="relative flex-col w-full h-full min-w-0 min-h-0 grow bg-n-solid-1"
      :class="showConversationOnMobile ? 'flex' : 'hidden md:flex'"
      @dragenter="onDragEnter"
      @dragover="onDragOver"
      @dragleave="onDragLeave"
      @drop="onDrop"
    >
      <!-- Aviso de soltar: cobre a conversa, mas deixa o evento passar (o drop
           e tratado pela section). -->
      <div
        v-if="isDragging"
        class="absolute inset-0 z-30 flex flex-col items-center justify-center gap-2 m-2 text-base font-medium border-2 border-dashed rounded-lg pointer-events-none border-n-brand bg-n-solid-1/90 text-n-slate-12"
        data-testid="file-drop-overlay"
      >
        <Icon icon="i-lucide-upload" class="size-8 text-n-brand" />
        {{ t('INTERNAL_CHAT.COMPOSER.DROP_HERE') }}
      </div>

      <template v-if="activeRoom">
        <ChatHeader
          :room="activeRoom"
          :peer="peer"
          :pinned-count="pinnedMessages.length"
          :can-edit="isAdministrator"
          :members-open="membersOpen"
          @back="showConversationOnMobile = false"
          @search="value => (messageQuery = value)"
          @toggle-members="membersOpen = !membersOpen"
          @edit="editChannelDialog?.open(activeRoom)"
          @manage-members="openManageMembers"
          @delete-channel="askDeleteChannel"
          @toggle-pinned="showPinnedMessages = !showPinnedMessages"
        />

        <div
          v-if="showPinnedMessages"
          class="flex flex-col gap-1 px-4 py-2 border-b max-h-40 overflow-y-auto border-n-weak bg-n-amber-2"
        >
          <p v-if="!pinnedMessages.length" class="text-xs text-n-slate-10 mb-0">
            {{ t('INTERNAL_CHAT.MESSAGE.NO_PINNED') }}
          </p>
          <div
            v-for="pinned in pinnedMessages"
            :key="pinned.id"
            class="flex items-baseline gap-2 text-xs"
          >
            <span class="font-medium text-n-slate-12">
              {{ userFor(pinned.userId)?.name }}
            </span>
            <span class="truncate text-n-slate-11">{{ pinned.body }}</span>
          </div>
        </div>

        <div
          ref="scrollerRef"
          class="flex flex-col py-2 overflow-y-auto grow"
          @scroll.passive="onScroll"
        >
          <!-- O miolo e' o que cresce com mensagem nova e imagem carregada: o `useStickToBottom` o
               observa para manter a conversa no fim. -->
          <div ref="contentRef" class="flex flex-col">
            <!-- Rolar ate' o topo ja' carrega; o botao cobre o caso em que nao
                 ha' o que rolar (busca, mensagens apagadas). -->
            <button
              v-if="activeRoom.hasMore"
              type="button"
              class="self-center px-3 py-1 my-1 text-xs rounded-md text-n-blue-11 hover:bg-n-alpha-2"
              :disabled="activeRoom.isLoadingOlder"
              data-testid="load-older"
              @click="loadOlder"
            >
              {{
                activeRoom.isLoadingOlder
                  ? t('INTERNAL_CHAT.LOADING_OLDER')
                  : t('INTERNAL_CHAT.LOAD_OLDER')
              }}
            </button>
            <template
              v-for="(message, index) in visibleMessages"
              :key="message.id"
            >
              <div
                v-if="index === unreadDividerIndex"
                class="flex items-center gap-3 px-4 py-2"
              >
                <span class="h-px grow bg-n-ruby-8" />
                <span class="text-xs font-medium text-n-ruby-11">
                  {{ t('INTERNAL_CHAT.UNREAD_DIVIDER', { count: unreadFrom }) }}
                </span>
                <span class="h-px grow bg-n-ruby-8" />
              </div>

              <!-- Mudou o dia: linha com a data por extenso, como no Discord. -->
              <div
                v-if="startsNewDay(message, visibleMessages[index - 1])"
                class="flex items-center gap-3 px-4 pt-4 pb-1"
                role="separator"
                data-testid="day-divider"
              >
                <span class="h-px grow bg-n-weak" />
                <span class="text-xs font-semibold text-n-slate-10">
                  {{ dayLabel(message.createdAt, locale) }}
                </span>
                <span class="h-px grow bg-n-weak" />
              </div>

              <ChatMessage
                :message="message"
                :author="userFor(message.userId)"
                :users="users"
                :current-user-id="currentUserId"
                :grouped="isGrouped(index)"
                :replied-message="
                  message.replyTo ? messageAt(message.replyTo) : null
                "
                :replied-author="
                  message.replyTo
                    ? userFor(messageAt(message.replyTo)?.userId)
                    : null
                "
                :can-delete-any="isAdministrator"
                @reply="value => (replyTo = value)"
                @react="react"
                @pin="togglePin"
                @mark-unread="markUnread"
                @delete="askDelete"
                @edit="editMessage"
                @open-image="attachment => (lightboxAttachment = attachment)"
                @open-ticket="openTicket"
              />
            </template>
          </div>

          <p
            v-if="!visibleMessages.length"
            class="px-4 py-8 text-sm text-center text-n-slate-10"
          >
            {{
              messageQuery
                ? t('INTERNAL_CHAT.SEARCH_EMPTY')
                : t('INTERNAL_CHAT.ROOM_EMPTY')
            }}
          </p>
        </div>

        <p
          v-if="activeRoom.canPost === false"
          class="flex items-center gap-2 px-4 py-3 m-0 text-sm border-t text-n-slate-11 border-n-weak"
        >
          <Icon icon="i-lucide-lock" class="flex-shrink-0 size-4" />
          {{ t('INTERNAL_CHAT.COMPOSER.READ_ONLY') }}
        </p>

        <ChatComposer
          v-else
          ref="composerRef"
          :channel-id="activeRoomId"
          :users="users"
          :reply-to="replyTo"
          :reply-author="replyTo ? userFor(replyTo.userId) : null"
          :placeholder="
            isChannel
              ? t('INTERNAL_CHAT.COMPOSER.PLACEHOLDER_CHANNEL', {
                  name: activeRoom.name,
                })
              : t('INTERNAL_CHAT.COMPOSER.PLACEHOLDER_DIRECT', {
                  name: peer?.name,
                })
          "
          @send="send"
          @cancel-reply="replyTo = null"
        />
      </template>

      <p v-else class="p-8 text-sm text-center text-n-slate-10">
        {{ t('INTERNAL_CHAT.NO_ROOM') }}
      </p>
    </section>

    <!-- Irmao da conversa, e nao sobreposto a ela: a lista de membros e para ser
         consultada ENQUANTO se le o canal. Escondido no celular, onde nao cabem
         duas colunas. -->
    <ChannelMembersPanel
      v-if="membersOpen && activeRoom && isChannel"
      class="hidden lg:flex"
      :room="activeRoom"
      :users="users"
      @close="membersOpen = false"
    />

    <NewConversationDialog
      ref="newConversationDialog"
      :users="users"
      :current-user-id="currentUserId"
      @select="startConversation"
    />

    <CreateChannelDialog
      ref="createChannelDialog"
      :users="users"
      :current-user-id="currentUserId"
      @create="createChannel"
    />

    <ManageMembersDialog
      ref="manageMembersDialog"
      :users="users"
      :current-user-id="currentUserId"
      @add="addMember"
      @remove="removeMember"
    />

    <EditChannelDialog
      ref="editChannelDialog"
      :users="users"
      @save="saveChannel"
    />

    <!-- `alert` porque a pergunta e sobre algo que nao tem volta: o dialogo se
         apresenta como aviso, nao como formulario. -->
    <Dialog
      ref="deleteDialog"
      type="alert"
      width="sm"
      :title="t('INTERNAL_CHAT.MESSAGE.DELETE_TITLE')"
      :description="t('INTERNAL_CHAT.MESSAGE.DELETE_CONFIRM')"
      :confirm-button-label="t('INTERNAL_CHAT.MESSAGE.DELETE')"
      @confirm="confirmDelete"
    />

    <Dialog
      ref="deleteChannelDialog"
      type="alert"
      width="sm"
      :title="
        isDeletingDirect
          ? t('INTERNAL_CHAT.SIDEBAR.DELETE_CONVERSATION')
          : t('INTERNAL_CHAT.HEADER.DELETE_CHANNEL')
      "
      :description="
        isDeletingDirect
          ? t('INTERNAL_CHAT.SIDEBAR.DELETE_CONVERSATION_CONFIRM')
          : t('INTERNAL_CHAT.HEADER.DELETE_CHANNEL_CONFIRM')
      "
      :confirm-button-label="
        isDeletingDirect
          ? t('INTERNAL_CHAT.SIDEBAR.DELETE_CONVERSATION')
          : t('INTERNAL_CHAT.HEADER.DELETE_CHANNEL')
      "
      @confirm="deleteChannel"
    />

    <ImageLightbox
      :attachment="lightboxAttachment"
      @close="lightboxAttachment = null"
    />
  </div>
</template>
