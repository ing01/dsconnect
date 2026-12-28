<script>
import { ref } from 'vue';
import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import { frontendURL } from 'dashboard/helper/URLHelper';
import { parseAPIErrorResponse } from 'dashboard/store/utils/api';
import NextButton from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import NextInput from 'dashboard/components-next/input/Input.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import TicketBoard from '../components/TicketBoard.vue';
import TicketCreateDialog from '../components/create/TicketCreateDialog.vue';
import TicketQuickActions from '../components/detail/actions/TicketQuickActions.vue';
import TicketAvatarFilterRow from '../components/TicketAvatarFilterRow.vue';
import TicketMesaSelector from '../components/TicketMesaSelector.vue';
import TicketSortMenu from '../components/TicketSortMenu.vue';
import { readSortPreference, writeSortPreference } from '../helpers/ticketSort';
import { openInWorkspaceTab } from '../helpers/openInWorkspaceTab';
import { isSupportTeamName } from '../helpers/phoneCall';
import {
  agentFilterSettings,
  agentsWithTickets,
  keepCurrentMembers,
  readSavedAgentFilter,
  sortAgentsMeFirst,
  writeAgentFilter,
} from '../helpers/boardAgentFilter';
import { useBoardDensity } from '../composables/useBoardDensity';
import { useKeepAliveScroll } from '../composables/useKeepAliveScroll';
import TicketDetailedSearchModal from '../components/TicketDetailedSearchModal.vue';
import TicketImpededModal from '../components/TicketImpededModal.vue';

const LAST_TEAM_STORAGE_KEY = 'ticket-kanban-last-team-id';

export default {
  // Casado com o `include="TicketsPage"` do KeepAlive em
  // TicketsWorkspaceRouteView.vue - sem o nome explicito aqui, o KeepAlive
  // nao reconhece esta pagina e ela volta a ser destruida/recriada a cada
  // ida e volta do Kanban, perdendo filtro e rolagem de novo.
  name: 'TicketsPage',
  components: {
    NextButton,
    Spinner,
    NextInput,
    Icon,
    TicketBoard,
    TicketCreateDialog,
    TicketQuickActions,
    TicketAvatarFilterRow,
    TicketMesaSelector,
    TicketSortMenu,
    TicketDetailedSearchModal,
    TicketImpededModal,
  },
  // Tamanho dos cards, compartilhado com o quadro do Sprint ativo (Backlog).
  setup() {
    const { isCompact, toggleDensity } = useBoardDensity();
    // Abrir um ticket (aba no topo) e voltar mantinha o quadro vivo, mas o
    // navegador zera a rolagem de cada coluna quando a tela sai da pagina - a
    // pessoa que tinha descido ate o fim de uma coluna voltava para o topo
    // (relato da Ingrid, 2026-11-25). Mesma correcao do Backlog e dos Projetos.
    const pageRoot = ref(null);
    useKeepAliveScroll(pageRoot);
    return { isCompact, toggleDensity, pageRoot };
  },
  data() {
    return {
      showCreateForm: false,
      // Which ticket the card menu is acting on; the shared
      // dialogs load its detail payload from this.
      actionTicketId: null,
      showDetailedSearch: false,
      // Com que filtros a busca detalhada abre. Vazio pelo botao de sempre;
      // `{ blocked: true }` pelo botao "Tickets impedidos".
      showImpededList: false,
      targetColumnId: null,
      selectedTeamId: null,
      selectedAgentIds: [],
      quickSearch: '',
      // "Ligacoes": mostra no quadro so' os tickets de atendimento por telefone.
      phoneCallOnly: false,
      sort: null,
      // Any Estagio can be hidden from the board (TicketColumn#hidden,
      // Configuracoes > Estagios) - "Finalizado" is not a special case
      // anymore, see TicketBoard.vue.
    };
  },
  computed: {
    ...mapGetters({
      teams: 'teams/getTeams',
      board: 'ticketColumns/getBoard',
      boardUIFlags: 'ticketColumns/getUIFlags',
      teamMembersByTeam: 'teamMembers/getTeamMembers',
      currentAccountId: 'getCurrentAccountId',
      currentUserId: 'getCurrentUserID',
      uiSettings: 'getUISettings',
    }),
    selectedBoard() {
      return this.selectedTeamId ? this.board(this.selectedTeamId) : null;
    },
    // O botao "Ligacoes" so' existe na Mesa de Suporte.
    isSupportBoard() {
      const team = this.teams.find(item => item.id === this.selectedTeamId);
      return isSupportTeamName(team?.name);
    },
    // A pessoa logada primeiro, e os demais por nome.
    mesaAgents() {
      return this.selectedTeamId
        ? sortAgentsMeFirst(
            this.teamMembersByTeam(this.selectedTeamId),
            this.currentUserId
          )
        : [];
    },
    // Os avatares do filtro: so quem tem ticket nesta Mesa. O filtro salvo continua sendo
    // conferido contra todos os membros (`mesaAgents`).
    filterAgents() {
      return agentsWithTickets(
        this.mesaAgents,
        this.selectedBoard,
        this.selectedAgentIds
      );
    },
    isLoading() {
      return this.boardUIFlags.isFetching && !this.selectedBoard;
    },
  },
  watch: {
    // Quem saiu da Mesa deixa o filtro: um filtro preso a alguem que nao aparece na linha de
    // avatares esconderia todos os tickets sem como desfazer.
    mesaAgents(members) {
      if (!members.length || !this.selectedAgentIds.length) return;

      const current = keepCurrentMembers(this.selectedAgentIds, members);
      if (current.length !== this.selectedAgentIds.length) {
        this.selectAgentFilter(current);
      }
    },
    selectedTeamId(teamId) {
      if (!teamId) return;
      window.localStorage.setItem(LAST_TEAM_STORAGE_KEY, teamId);
      // O filtro de agente volta como estava nesta Mesa (inclusive depois de passar por
      // outra aba, que desmonta o modulo); a busca rapida nao e' guardada.
      this.selectedAgentIds = readSavedAgentFilter(
        this.uiSettings,
        this.currentAccountId,
        teamId
      );
      this.quickSearch = '';
      // O filtro de ligacoes nao acompanha a troca de Mesa: numa Mesa sem o botao
      // ele ficaria ligado e escondido, sem como desfazer.
      this.phoneCallOnly = false;
      // Sorting is remembered per Mesa, so it is reloaded rather than cleared.
      this.sort = readSortPreference(this.currentAccountId, teamId);
      this.loadMesa(teamId);
    },
  },
  mounted() {
    this.$store.dispatch('teams/get').then(() => this.pickInitialTeam());
  },
  // So dispara em visitas SEGUINTES: o KeepAlive chama `activated` tambem na
  // primeira montagem (junto com `mounted`, acima), mas `selectedTeamId`
  // ainda esta nulo nesse instante - o guard abaixo evita um fetch duplicado
  // no primeiro carregamento. Reler o quadro ao voltar (e nao so confiar no
  // que ficou em cache) importa porque outro atendente pode ter movido um
  // ticket enquanto esta tela estava em segundo plano.
  activated() {
    if (this.selectedTeamId) {
      this.loadMesa(this.selectedTeamId);
    }
  },
  methods: {
    // A brand-new account has no Mesa at all, which would leave the Kanban on a
    // dead-end empty state. Provisioning is server-side and idempotent, so this
    // only ever creates the default Mesa once.
    async bootstrapDefaultMesa() {
      try {
        await this.$store.dispatch('ticketColumns/ensureDefaultMesa');
        await this.$store.dispatch('teams/get');
      } catch (error) {
        // Falls through to the "no Mesa configured" empty state.
      }
    },
    async pickInitialTeam() {
      if (!this.teams.length) {
        await this.bootstrapDefaultMesa();
      }
      const savedId = Number(
        window.localStorage.getItem(LAST_TEAM_STORAGE_KEY)
      );
      const savedTeamExists =
        savedId && this.teams.some(team => team.id === savedId);
      this.selectedTeamId = savedTeamExists
        ? savedId
        : this.teams[0]?.id || null;
      if (this.selectedTeamId) {
        this.sort = readSortPreference(
          this.currentAccountId,
          this.selectedTeamId
        );
        this.loadMesa(this.selectedTeamId);
      }
    },
    loadMesa(teamId) {
      this.$store.dispatch('ticketColumns/fetchBoard', teamId);
      this.$store.dispatch('teamMembers/get', { teamId });
    },
    selectTeam(teamId) {
      this.selectedTeamId = Number(teamId);
    },
    openDetailedSearch() {
      this.showDetailedSearch = true;
    },
    // Tela propria (nao o modal de Busca detalhada) - pedido da Ingrid,
    // 2026-11-09: um botao ao lado do titulo "Tickets", sem entrada no menu
    // lateral, pra nao lota-lo.
    openAdvancedManagement() {
      this.$router.push(
        frontendURL(`accounts/${this.currentAccountId}/tickets/advanced`)
      );
    },
    // Tela propria, e nao a busca detalhada com um filtro: a pergunta aqui e so
    // "o que esta travado comigo?", e os filtros da busca atrapalham a resposta.
    openImpededSearch() {
      this.showImpededList = true;
    },
    // The filter row resolves add/remove/clear and hands over the full list.
    selectAgentFilter(agentIds) {
      this.selectedAgentIds = agentIds;
      writeAgentFilter(this.currentAccountId, this.selectedTeamId, agentIds);
      this.$store.dispatch(
        'updateUISettings',
        agentFilterSettings(
          this.uiSettings,
          this.currentAccountId,
          this.selectedTeamId,
          agentIds
        )
      );
    },
    updateSort(sort) {
      this.sort = sort;
      writeSortPreference(this.currentAccountId, this.selectedTeamId, sort);
    },
    openTicketDetail(ticket, event) {
      const path = frontendURL(
        `accounts/${this.currentAccountId}/tickets/${ticket.id}`
      );
      if (openInWorkspaceTab(ticket, event)) return;
      this.$router.push(path);
    },
    async applyTransition(action, ticket) {
      try {
        const updated = await this.$store.dispatch(
          `tickets/${action}Ticket`,
          ticket.id
        );
        this.$store.dispatch('ticketColumns/applyRealtimeTicket', updated);
      } catch (error) {
        useAlert(this.$t('TICKET.API.ERROR_MESSAGE'));
      }
    },
    // Reopening is the one transition a card still fires directly: it has no
    // requirements of its own, unlike closing.
    reopenTicket(ticket) {
      this.applyTransition('reopen', ticket);
    },
    // Every other action is the same flow the ticket page uses, so the card
    // hands it to the shared dialogs rather than repeating the wiring.
    onCardMenuAction({ action, ticket }) {
      if (action === 'reopen') {
        this.reopenTicket(ticket);
        return;
      }

      this.actionTicketId = ticket.id;
      // The dialogs mount once the detail payload has arrived.
      this.$nextTick(() => this.$refs.quickActions?.open(action));
    },
    // The board refetches so a ticket that was closed, transferred or merged
    // leaves the column it was in.
    onTicketChanged() {
      if (this.selectedTeamId) {
        this.$store.dispatch('ticketColumns/fetchBoard', this.selectedTeamId);
      }
    },
    // Opening a ticket goes through the shared creation form; the Mesa and the
    // Estagio are already known from the column that was clicked.
    openAddTicket(column) {
      this.targetColumnId = column.id;
      this.showCreateForm = true;
    },

    // Fechar o modal destroi o formulario (Modal.vue renderiza o slot dentro de
    // um `v-if`), entao o que foi digitado se perde junto - que e o esperado de
    // um Cancelar. So o Estagio de destino precisa ser limpo a mao, por viver
    // aqui e nao no formulario.
    closeCreateForm() {
      this.showCreateForm = false;
      this.targetColumnId = null;
    },

    // `keepOpen` vem do "Criar e abrir outro": nesse caso o formulario segue
    // aberto para o proximo ticket.
    // Sem `keepOpen`, abre direto o ticket recem-criado: ninguem o viu ainda, e
    // a pessoa nao precisa procura-lo no quadro.
    onTicketCreated({ ticket, keepOpen } = {}) {
      this.onTicketChanged();
      if (keepOpen) return;

      this.closeCreateForm();
      if (ticket?.id) this.openTicketDetail(ticket);
    },
    async moveTicket({ ticketId, ticketColumnId, position }) {
      try {
        await this.$store.dispatch('ticketColumns/moveTicket', {
          teamId: this.selectedTeamId,
          id: ticketId,
          ticketColumnId,
          position,
        });
      } catch (error) {
        // Desistiu da janela do modulo e versao: o cartao ja voltou, sem aviso.
        if (error?.cancelled) return;
        // A blocked move (e.g. a column requiring Vencimento/Agendamento/
        // Apontamento/Responsavel) carries a specific message worth showing
        // instead of the generic move-failed alert.
        useAlert(
          parseAPIErrorResponse(error) || this.$t('TICKET.API.MOVE_ERROR')
        );
      }
    },
  },
};
</script>

<template>
  <div
    ref="pageRoot"
    class="flex flex-col w-full h-full min-h-0 min-w-0"
    :class="isCompact ? 'p-2 gap-2' : 'p-4 gap-4'"
  >
    <!-- `w-full min-w-0` is what keeps this page inside the shell: it is a flex
         item of Dashboard.vue's <main>, so without them its width is driven by
         the Kanban's max-content (every column added) and the header controls
         get pushed past the clipping edge of <main>. -->
    <header
      class="flex flex-col w-full min-w-0 flex-shrink-0"
      :class="isCompact ? 'gap-2' : 'gap-3'"
    >
      <div class="flex items-center gap-2">
        <h1
          class="font-medium text-n-slate-12"
          :class="isCompact ? 'text-base' : 'text-xl'"
        >
          {{ $t('TICKET.HEADER') }}
        </h1>
        <NextButton
          icon="i-lucide-list-filter"
          ghost
          slate
          size="sm"
          :label="$t('TICKET.ADVANCED_MANAGEMENT.BUTTON')"
          @click="openAdvancedManagement"
        />
      </div>
      <p v-if="!isCompact" class="text-sm text-n-slate-11">
        {{ $t('TICKET.DESCRIPTION') }}
      </p>

      <!-- Mesa and Busca detalhada never shrink; the agent filter takes the
           slack and wraps to its own line first when space runs out. -->
      <div class="flex items-center gap-3 w-full min-w-0 flex-wrap">
        <TicketMesaSelector
          v-if="teams.length"
          :teams="teams"
          :selected-team-id="selectedTeamId"
          @select="selectTeam"
        />

        <TicketAvatarFilterRow
          v-if="selectedTeamId"
          :agents="filterAgents"
          :selected-agent-ids="selectedAgentIds"
          class="flex-1 min-w-[14rem] order-last sm:order-none"
          @select="selectAgentFilter"
        />

        <!-- Quick search filters the loaded board on the spot; the detailed
             search next to it stays the modal that queries the API. -->
        <NextInput
          v-if="selectedTeamId"
          v-model="quickSearch"
          type="search"
          size="sm"
          class="group w-56 min-w-0 flex-shrink-0 ltr:ml-auto rtl:mr-auto [&>input]:ltr:!pl-8 [&>input]:rtl:!pr-8 [&>input]:!rounded-[0.625rem]"
          :placeholder="$t('TICKET.SEARCH.QUICK_PLACEHOLDER')"
          :aria-label="$t('TICKET.SEARCH.QUICK_PLACEHOLDER')"
        >
          <template #prefix>
            <Icon
              icon="i-lucide-search"
              class="absolute top-1/2 -translate-y-1/2 text-n-slate-11 group-focus-within:text-n-brand size-3.5 ltr:left-2.5 rtl:right-2.5"
            />
          </template>
        </NextInput>

        <TicketSortMenu
          v-if="selectedTeamId"
          :sort="sort"
          @update="updateSort"
        />

        <!-- Tamanho dos cards: sozinho pela tela, ate a pessoa escolher. -->
        <NextButton
          v-if="selectedTeamId"
          v-tooltip="
            isCompact
              ? $t('TICKET.BOARD.DENSITY_COMFORTABLE')
              : $t('TICKET.BOARD.DENSITY_COMPACT')
          "
          :icon="
            isCompact ? 'i-lucide-unfold-vertical' : 'i-lucide-fold-vertical'
          "
          faded
          slate
          size="sm"
          class="flex-shrink-0"
          :aria-label="
            isCompact
              ? $t('TICKET.BOARD.DENSITY_COMFORTABLE')
              : $t('TICKET.BOARD.DENSITY_COMPACT')
          "
          @click="toggleDensity"
        />

        <!-- Atendimentos por telefone (Suporte): liga e desliga o recorte do quadro. -->
        <NextButton
          v-if="isSupportBoard"
          icon="i-lucide-phone"
          :faded="!phoneCallOnly"
          :solid="phoneCallOnly"
          blue
          size="sm"
          class="flex-shrink-0"
          data-testid="phone-call-filter"
          :aria-pressed="phoneCallOnly"
          :label="$t('TICKET.PHONE_CALL.FILTER_BOARD')"
          @click="phoneCallOnly = !phoneCallOnly"
        />

        <NextButton
          icon="i-lucide-octagon-pause"
          faded
          amber
          size="sm"
          class="flex-shrink-0"
          :label="$t('TICKET.IMPEDIMENT.LIST_BUTTON')"
          @click="openImpededSearch"
        />

        <NextButton
          icon="i-lucide-search"
          faded
          slate
          size="sm"
          class="flex-shrink-0"
          :class="selectedTeamId ? '' : 'ltr:ml-auto rtl:mr-auto'"
          :label="$t('TICKET.SEARCH.BUTTON')"
          @click="openDetailedSearch"
        />
      </div>
    </header>

    <div
      v-if="!teams.length"
      class="flex flex-1 flex-col items-center justify-center gap-3 text-center"
    >
      <h2 class="text-base font-medium text-n-slate-12">
        {{ $t('TICKET.EMPTY.TITLE') }}
      </h2>
      <p class="text-sm text-n-slate-11 max-w-sm">
        {{ $t('TICKET.EMPTY.NO_MESA_DESC') }}
      </p>
    </div>

    <div
      v-else-if="isLoading"
      class="flex items-center justify-center gap-2 flex-1 text-n-slate-11"
    >
      <Spinner />
      <span class="text-sm">{{ $t('TICKET.LOADING') }}</span>
    </div>

    <TicketBoard
      v-else-if="selectedBoard"
      :board="selectedBoard"
      :account-id="currentAccountId"
      :team-id="selectedTeamId"
      :agents="mesaAgents"
      :filters="{
        assigneeIds: selectedAgentIds,
        query: quickSearch,
        phoneCallOnly,
      }"
      :sort="sort"
      :compact="isCompact"
      class="flex-1 min-h-0 min-w-0"
      @add-ticket="openAddTicket"
      @open-ticket="openTicketDetail"
      @move-ticket="moveTicket"
      @menu-action="onCardMenuAction"
    />

    <!-- The ticket actions, shared with the detail page: same store actions,
         same permissions, same backend validations. -->
    <TicketQuickActions
      ref="quickActions"
      :ticket-id="actionTicketId"
      @changed="onTicketChanged"
    />

    <!-- Creation uses the shared form; the edit dialog below still serves the
         card's "Editar" action. -->
    <woot-modal
      v-model:show="showCreateForm"
      :on-close="closeCreateForm"
      size="large"
    >
      <TicketCreateDialog
        allow-create-another
        :context="{ teamId: selectedTeamId, ticketColumnId: targetColumnId }"
        @close="closeCreateForm"
        @created="onTicketCreated"
      />
    </woot-modal>

    <woot-modal
      v-model:show="showDetailedSearch"
      :on-close="() => (showDetailedSearch = false)"
      size="medium"
    >
      <TicketDetailedSearchModal :teams="teams" />
    </woot-modal>

    <woot-modal
      v-model:show="showImpededList"
      :on-close="() => (showImpededList = false)"
      size="medium"
    >
      <!-- Remonta a cada abertura, e por isso rebusca: a lista precisa refletir
           os impedimentos retirados desde a ultima vez. -->
      <TicketImpededModal @close="showImpededList = false" />
    </woot-modal>
  </div>
</template>
