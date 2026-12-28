<script>
import WootLabel from 'dashboard/components-next/label/Label.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import NextButton from 'dashboard/components-next/button/Button.vue';
import DropdownMenu from 'dashboard/components-next/dropdown-menu/DropdownMenu.vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import { format, parseISO, isPast } from 'date-fns';
import { statusColor, priorityColor } from '../helpers/ticketLabels';
import { ticketSubject } from '../helpers/ticketSubject';
import { canCancelTickets } from '../helpers/ticketPermissions';
import { getUserPermissions } from 'dashboard/helper/permissionsHelper';

export default {
  components: {
    WootLabel,
    Icon,
    NextButton,
    DropdownMenu,
    Avatar,
  },
  props: {
    ticket: {
      type: Object,
      required: true,
    },
    agents: {
      type: Array,
      default: () => [],
    },
    // Modo leitura: o cartao continua o mesmo, sem o menu de acoes - usado na
    // Area do Cliente, onde nenhuma dessas acoes e do cliente. Padrao `false`,
    // entao o Kanban dos agentes nao muda.
    readOnly: {
      type: Boolean,
      default: false,
    },
    // O card da coluna "Finalizado" (TicketColumn#kind == 'completed') ganha
    // um tratamento visual proprio - ver `cardClass` abaixo.
    isCompleted: {
      type: Boolean,
      default: false,
    },
    // Titulo completo (`[EMPRESA] | [SOLICITANTE] | [TITULO]`) em vez de so' o
    // problema - usado no quadro do Modulo de Desenvolvimento.
    fullSubject: {
      type: Boolean,
      default: false,
    },
    // Cartao enxuto, para caberem varios tickets na tela (monitor pequeno): titulo menor,
    // sem a linha da sprint, sem o selo de status 'aberto' e com prioridade, prazo,
    // conversas e responsavel numa linha so'. Padrao `false`: Backlog e Area do Cliente
    // continuam com o cartao cheio.
    compact: {
      type: Boolean,
      default: false,
    },
    // Quadro do Sprint ativo: marca o ticket que nao tem ticket pai.
    markWithoutParent: {
      type: Boolean,
      default: false,
    },
  },
  // The menu now carries its intent in one event: the card names the action,
  // the page decides how to run it.
  emits: ['click', 'menuAction'],
  data() {
    return {
      showMenu: false,
      // Posicao do menu na janela. Ele e desenhado fora do card (vide o
      // Teleport no template), entao precisa saber onde o botao esta.
      menuStyle: {},
    };
  },
  computed: {
    // "Finalizado" ganha um verde/teal inteiro (mesmo tom que o selo de
    // status "resolvido" ja usa - ver ticketLabels.js) em vez do card neutro
    // padrao, pra bater o olho ja diferenciar um ticket concluido dos demais.
    cardClass() {
      return this.isCompleted
        ? 'border-n-teal-7 bg-n-teal-4 hover:border-n-teal-8'
        : 'border-n-weak bg-n-solid-1 hover:border-n-slate-6';
    },
    subject() {
      return ticketSubject(this.ticket);
    },
    priorityColor() {
      return priorityColor(this.ticket.priority);
    },
    priorityLabel() {
      return this.ticket.priority
        ? this.$t(`TICKET.FORM.PRIORITY.${this.ticket.priority.toUpperCase()}`)
        : '';
    },
    statusColor() {
      return statusColor(this.ticket.status);
    },
    showWithoutParent() {
      return this.markWithoutParent && !this.ticket.parent_id;
    },
    // O selo so faz sentido enquanto o pai segue aberto.
    hasChildCompleted() {
      return !!this.ticket.child_completed_at && this.ticket.status === 'open';
    },
    statusLabel() {
      return this.ticket.status
        ? this.$t(`TICKET.STATUS.${this.ticket.status.toUpperCase()}`)
        : '';
    },
    assignee() {
      return this.agents.find(a => a.id === this.ticket.assignee_id) || null;
    },
    assigneeName() {
      return this.assignee?.name || '';
    },
    conversationCount() {
      return this.ticket.conversation_ids?.length || 0;
    },
    dueDateLabel() {
      return this.ticket.due_date
        ? format(parseISO(this.ticket.due_date), 'dd/MM HH:mm')
        : '';
    },
    isOverdue() {
      return (
        this.ticket.status === 'open' &&
        !!this.ticket.due_date &&
        isPast(parseISO(this.ticket.due_date))
      );
    },
    scheduledAtLabel() {
      return this.ticket.scheduled_at
        ? format(parseISO(this.ticket.scheduled_at), 'dd/MM HH:mm')
        : '';
    },
    // So aparece quando o ticket tem o tipo preenchido - nenhuma Mesa fora do
    // Modulo de Desenvolvimento envia esse campo, entao o card dela nunca
    // ganha esse icone.
    compileModules() {
      return Array.isArray(this.ticket.compile_modules)
        ? this.ticket.compile_modules
        : [];
    },
    // Linha do desenvolvimento: sprint + modulos a compilar + "Com DLL". Some
    // inteira em ticket sem nenhum dos tres (toda Mesa fora do modulo). Modulos
    // e DLL aparecem tambem no card compacto (o quadro vira compacto sozinho em
    // janela menor) e nao dependem do sprint; so' o sprint some no compacto.
    showSprint() {
      return !!this.ticket.sprint_name && !this.compact;
    },
    showDevLine() {
      return (
        this.showSprint ||
        this.compileModules.length > 0 ||
        !!this.ticket.compile_dll
      );
    },
    developmentTypeIcon() {
      if (this.ticket.development_type === 'bug') return 'i-lucide-bug';
      if (this.ticket.development_type === 'task')
        return 'i-lucide-square-check';
      if (this.ticket.development_type === 'story') return 'i-lucide-book-open';
      return '';
    },
    canCancel() {
      const { getters } = this.$store;
      const permissions = getUserPermissions(
        getters.getCurrentUser || { accounts: [] },
        getters.getCurrentAccountId
      );
      return canCancelTickets(getters.getCurrentRole, permissions);
    },
    menuItems() {
      // The operational actions, all of them already implemented elsewhere in
      // the module - the card only names them and the page wires them up.
      // `open` is gone on purpose: clicking the card already opens the ticket.
      // So are `edit` and `resolve`: editing happens inside the ticket, and
      // closing is what represents the end of an attendance.
      const items = [];

      if (this.ticket.status === 'open') {
        items.push(
          {
            label: this.$t('TICKET.CARD.MENU.ASSIGN_TO_ME'),
            action: 'assignToMe',
            value: 'assignToMe',
            icon: 'i-lucide-user-check',
          },
          {
            label: this.$t('TICKET.CARD.MENU.SEND_COMMUNICATION'),
            action: 'sendCommunication',
            value: 'sendCommunication',
            icon: 'i-lucide-mail',
          },
          {
            label: this.$t('TICKET.CARD.MENU.MERGE'),
            action: 'merge',
            value: 'merge',
            icon: 'i-lucide-combine',
          },
          {
            label: this.$t('TICKET.CARD.MENU.CREATE_CHILD'),
            action: 'createChild',
            value: 'createChild',
            icon: 'i-lucide-git-branch-plus',
          },
          {
            label: this.$t('TICKET.CARD.MENU.TRANSFER'),
            action: 'transfer',
            value: 'transfer',
            icon: 'i-lucide-arrow-right-left',
          }
        );

        // `action: 'delete'` is what DropdownMenu paints in ruby, which is how
        // the closing entry reads as the end of the attendance. Ausente no
        // estagio Pendente: ainda nao ha atendimento a encerrar.
        if (this.ticket.ticket_column_kind !== 'pending') {
          items.push({
            label: this.$t('TICKET.CARD.MENU.CLOSE'),
            action: 'delete',
            value: 'close',
            icon: 'i-lucide-circle-x',
          });
        }
        // So' quem pode cancelar (administrador ou a permissao `ticket_cancel`; o servidor
        // recusa o resto). O cartao nao carrega o veredito do servidor, entao olha o papel e
        // as permissoes direto.
        if (this.canCancel) {
          items.push({
            label: this.$t('TICKET.CARD.MENU.CANCEL'),
            action: 'delete',
            value: 'cancel',
            icon: 'i-lucide-ban',
          });
        }
      } else {
        // A terminal ticket is off the operational board; reopening is all that
        // is left to do with it.
        items.push({
          label: this.$t('TICKET.CARD.MENU.REOPEN'),
          action: 'reopen',
          value: 'reopen',
          icon: 'i-lucide-rotate-ccw',
        });
      }

      return items;
    },
  },
  beforeUnmount() {
    // O card some quando o ticket muda de coluna; os ouvintes da janela nao
    // podem sobreviver a ele.
    this.closeMenu();
  },
  methods: {
    toggleMenu() {
      if (this.showMenu) return this.closeMenu();

      this.positionMenu();
      this.showMenu = true;
      // A posicao e tirada uma vez, na abertura: rolar a coluna ou a pagina a
      // deixaria errada, e reposicionar a cada quadro custaria mais do que
      // simplesmente fechar.
      window.addEventListener('scroll', this.closeMenu, true);
      window.addEventListener('resize', this.closeMenu);
      return undefined;
    },
    // Ancorado pela janela, e nao pelo card: a coluna do Kanban rola e recorta
    // o que passa das bordas dela, entao um menu preso ao card fica cortado
    // quando a coluna tem poucos cartoes.
    positionMenu() {
      const trigger = this.$refs.menuTrigger?.$el || this.$refs.menuTrigger;
      if (!trigger?.getBoundingClientRect) return;

      const rect = trigger.getBoundingClientRect();
      const MENU_WIDTH = 192;
      const ESTIMATED_HEIGHT = 260;
      // Abre para cima quando nao ha espaco abaixo, para o menu nunca ficar
      // dependendo de rolagem para ser lido inteiro.
      const opensUpward =
        rect.bottom + ESTIMATED_HEIGHT > window.innerHeight &&
        rect.top > ESTIMATED_HEIGHT;

      this.menuStyle = {
        position: 'fixed',
        // Alinhado pela direita do botao, e preso na janela quando o card esta
        // proximo da borda esquerda.
        left: `${Math.max(8, rect.right - MENU_WIDTH)}px`,
        [opensUpward ? 'bottom' : 'top']: opensUpward
          ? `${window.innerHeight - rect.top + 4}px`
          : `${rect.bottom + 4}px`,
        zIndex: 50,
      };
    },
    closeMenu() {
      this.showMenu = false;
      window.removeEventListener('scroll', this.closeMenu, true);
      window.removeEventListener('resize', this.closeMenu);
    },
    // O selo some para todo mundo: o servidor limpa o campo e o evento ao vivo
    // atualiza o cartao.
    acknowledgeChildCompleted() {
      this.$store.dispatch('tickets/acknowledgeChildCompleted', this.ticket.id);
    },
    // Botão do meio não gera `click`; o `mousedown` cancelado acima evita a
    // rolagem automática do navegador.
    onAuxClick(event) {
      if (event.button === 1) this.$emit('click', this.ticket, event);
    },
    onMenuAction({ value }) {
      this.closeMenu();
      this.$emit('menuAction', { action: value, ticket: this.ticket });
    },
  },
};
</script>

<template>
  <div
    class="drag-handle group relative flex flex-col rounded-xl border cursor-pointer hover:shadow-sm transition-shadow"
    :class="[cardClass, compact ? 'gap-1 px-2 py-1.5' : 'gap-2 p-3']"
    @click="$emit('click', ticket, $event)"
    @mousedown.middle.prevent
    @auxclick="onAuxClick"
  >
    <Icon
      v-if="isCompleted"
      icon="i-lucide-circle-check"
      class="absolute -top-2 -left-2 size-5 rounded-full bg-n-solid-2 text-n-teal-9"
    />
    <div class="flex items-start justify-between gap-2">
      <p
        class="font-medium text-n-slate-12"
        :class="
          compact
            ? [
                'text-xs leading-tight',
                fullSubject ? 'line-clamp-3' : 'line-clamp-2',
              ]
            : 'text-sm line-clamp-2'
        "
        :title="fullSubject ? subject : ticket.title"
      >
        <Icon
          v-if="developmentTypeIcon"
          :icon="developmentTypeIcon"
          class="inline-block size-3.5 ltr:mr-0.5 rtl:ml-0.5 text-n-slate-10 align-text-top"
        />
        <span v-if="ticket.display_id" class="text-n-slate-10 font-normal">
          #{{ ticket.display_id }}
        </span>
        {{ fullSubject ? subject : ticket.title }}
      </p>
      <div v-if="!readOnly" class="flex-shrink-0">
        <NextButton
          ref="menuTrigger"
          icon="i-lucide-ellipsis-vertical"
          color="slate"
          variant="ghost"
          size="xs"
          class="opacity-0 group-hover:opacity-100"
          :class="showMenu ? 'opacity-100' : ''"
          @click.stop="toggleMenu"
        />
        <!-- Fora do card de proposito: dentro dele o menu e recortado pela
             rolagem da coluna. -->
        <Teleport to="body">
          <DropdownMenu
            v-if="showMenu"
            v-on-clickaway="closeMenu"
            :menu-items="menuItems"
            :style="menuStyle"
            class="w-48"
            @click.stop
            @action="onMenuAction"
          />
        </Teleport>
      </div>
    </div>

    <p
      v-if="ticket.company_name"
      class="text-n-slate-11 truncate"
      :class="compact ? 'text-[10px]' : 'text-xs'"
      :title="ticket.company_name"
    >
      {{ ticket.company_name }}
    </p>

    <!-- So aparece em ticket do Modulo de Desenvolvimento (com sprint, modulos
         a compilar ou DLL) - Mesas fora dele nunca tem nenhum dos tres. -->
    <div
      v-if="showDevLine"
      class="flex flex-wrap items-center gap-x-2 gap-y-0.5 text-n-slate-10 min-w-0"
      :class="compact ? 'text-[10px]' : 'text-xs'"
    >
      <p v-if="showSprint" class="truncate" :title="ticket.sprint_name">
        <Icon
          icon="i-lucide-rocket"
          class="inline-block size-3 ltr:mr-0.5 rtl:ml-0.5 align-text-top"
        />
        {{ ticket.sprint_name }}
      </p>
      <p
        v-if="compileModules.length"
        class="truncate"
        :title="compileModules.join(', ')"
      >
        <Icon
          icon="i-lucide-package"
          class="inline-block size-3 ltr:mr-0.5 rtl:ml-0.5 align-text-top"
        />
        {{ compileModules.join(', ') }}
      </p>
      <span
        v-if="ticket.compile_dll"
        class="px-1.5 rounded bg-n-amber-3 text-n-amber-11 font-medium"
      >
        {{ $t('TICKET.DEVELOPMENT_FIELDS.COMPILE.WITH_DLL') }}
      </span>
    </div>

    <div
      v-if="
        !compact ||
        ticket.blocked ||
        ticket.phone_call ||
        hasChildCompleted ||
        showWithoutParent ||
        (ticket.status && ticket.status !== 'open')
      "
      class="flex items-center flex-wrap gap-1.5"
    >
      <!-- Categoria primeiro: e a classificacao do ticket, bate o olho antes
           de qualquer selo de fluxo (status/prioridade/impedimento). So'
           aqui quando NAO compacto - o compacto mostra a mesma categoria na
           sua propria linha (mais abaixo), nunca as duas ao mesmo tempo. Cor
           configurada em Configuracoes > Tickets > Categorias - sem cor
           definida, cai no cinza padrao do WootLabel. Pedido da Ingrid,
           2026-11-16. -->
      <WootLabel
        v-if="ticket.ticket_category_name && !compact"
        :label="ticket.ticket_category_name"
        :color="ticket.ticket_category_color || 'slate'"
        compact
      />
      <!-- Impedido vem logo depois da Categoria: e a informacao que muda o
             que a pessoa faz com o cartao. Status e prioridade continuam ali,
             porque o ticket segue aberto. -->
      <WootLabel
        v-if="ticket.blocked"
        :label="$t('TICKET.IMPEDIMENT.LABEL')"
        color="amber"
        compact
      />
      <!-- Ticket para atender por ligacao (Suporte): o selo aparece ate no card
           compacto, porque e' o que a equipe procura no quadro. -->
      <span
        v-if="ticket.phone_call"
        class="inline-flex items-center gap-1 px-1.5 py-0.5 text-xs font-medium border rounded-md border-n-blue-6 bg-n-blue-3 text-n-blue-11"
        :title="$t('TICKET.PHONE_CALL.BADGE_TITLE')"
        data-testid="phone-call-badge"
      >
        <Icon icon="i-lucide-phone" class="size-3" />
        {{ $t('TICKET.PHONE_CALL.BADGE') }}
      </span>
      <WootLabel
        v-if="showWithoutParent"
        :label="$t('TICKET.BACKLOG.NO_PARENT')"
        color="amber"
        compact
        data-testid="no-parent"
      />
      <!-- Um ticket FILHO de desenvolvimento foi concluido: quem acompanha o
           quadro ve aqui, sem abrir nada. Clicar da o visto e tira o selo. -->
      <button
        v-if="hasChildCompleted"
        type="button"
        class="inline-flex items-center gap-1 px-1.5 py-0.5 text-xs font-medium border rounded-md border-n-teal-6 bg-n-teal-3 text-n-teal-11 hover:bg-n-teal-4"
        :title="
          $t('TICKET.CARD.CHILD_COMPLETED_TITLE', {
            id: ticket.child_completed_display_id,
          })
        "
        data-testid="child-completed-badge"
        @click.stop="acknowledgeChildCompleted"
      >
        <Icon icon="i-lucide-circle-check-big" class="size-3" />
        {{ $t('TICKET.CARD.CHILD_COMPLETED') }}
        <Icon icon="i-lucide-x" class="size-3 opacity-70" />
      </button>
      <WootLabel
        v-if="ticket.status && (!compact || ticket.status !== 'open')"
        :label="statusLabel"
        :color="statusColor"
        compact
      />
      <WootLabel
        v-if="ticket.priority && !compact"
        :label="priorityLabel"
        :color="priorityColor"
        compact
      />
      <span v-if="!ticket.priority && !compact" class="text-xs text-n-slate-10">
        {{ $t('TICKET.FORM.PRIORITY.NONE') }}
      </span>
    </div>

    <div
      v-if="!compact && (dueDateLabel || scheduledAtLabel)"
      class="flex items-center flex-wrap gap-x-3 gap-y-1"
    >
      <span
        v-if="dueDateLabel"
        class="flex items-center gap-1 text-xs"
        :class="isOverdue ? 'text-n-ruby-11 font-medium' : 'text-n-slate-11'"
      >
        <Icon icon="i-lucide-calendar-clock" class="size-3.5" />
        {{ $t('TICKET.CARD.DUE_DATE') }}: {{ dueDateLabel }}
        <span v-if="isOverdue">({{ $t('TICKET.CARD.OVERDUE') }})</span>
      </span>
      <span
        v-if="scheduledAtLabel"
        class="flex items-center gap-1 text-xs text-n-slate-11"
      >
        <Icon icon="i-lucide-calendar" class="size-3.5" />
        {{ $t('TICKET.CARD.SCHEDULED_AT') }}: {{ scheduledAtLabel }}
      </span>
    </div>

    <!-- Compacto: prioridade, prazo, conversas e responsavel numa linha so'. O nome
         do responsavel fica no tooltip do avatar. -->
    <div v-if="compact" class="flex items-center justify-between gap-2 min-w-0">
      <div class="flex items-center flex-wrap gap-x-2 gap-y-1 min-w-0">
        <WootLabel
          v-if="ticket.ticket_category_name"
          :label="ticket.ticket_category_name"
          :color="ticket.ticket_category_color || 'slate'"
          compact
        />
        <WootLabel
          v-if="ticket.priority"
          :label="priorityLabel"
          :color="priorityColor"
          compact
        />
        <span
          v-if="dueDateLabel"
          class="flex items-center gap-1 text-[10px]"
          :class="isOverdue ? 'text-n-ruby-11 font-medium' : 'text-n-slate-11'"
          :title="$t('TICKET.CARD.DUE_DATE')"
        >
          <Icon icon="i-lucide-calendar-clock" class="size-2.5" />
          {{ dueDateLabel }}
        </span>
        <span
          v-if="scheduledAtLabel"
          class="flex items-center gap-1 text-[10px] text-n-slate-11"
          :title="$t('TICKET.CARD.SCHEDULED_AT')"
        >
          <Icon icon="i-lucide-calendar" class="size-2.5" />
          {{ scheduledAtLabel }}
        </span>
      </div>
      <div class="flex items-center flex-shrink-0 gap-1.5">
        <span
          v-if="conversationCount"
          class="flex items-center gap-0.5 text-[10px] text-n-slate-11"
        >
          <Icon icon="i-lucide-message-circle" class="size-2.5" />
          {{ conversationCount }}
        </span>
        <span v-if="assigneeName" class="flex" :title="assigneeName">
          <Avatar
            :name="assigneeName"
            :src="assignee?.thumbnail"
            :size="16"
            rounded-full
            hide-offline-status
          />
        </span>
      </div>
    </div>

    <div v-else class="flex items-center justify-between gap-2">
      <div v-if="assigneeName" class="flex items-center gap-1.5 min-w-0">
        <Avatar
          :name="assigneeName"
          :src="assignee?.thumbnail"
          :size="20"
          rounded-full
          hide-offline-status
          class="flex-shrink-0"
        />
        <span class="text-xs text-n-slate-11 truncate" :title="assigneeName">{{
          assigneeName
        }}</span>
      </div>
      <div v-else />

      <div
        v-if="conversationCount"
        class="flex items-center gap-1 text-xs text-n-slate-11 flex-shrink-0"
      >
        <Icon icon="i-lucide-message-circle" class="size-3.5" />
        {{ conversationCount }}
      </div>
    </div>
  </div>
</template>
