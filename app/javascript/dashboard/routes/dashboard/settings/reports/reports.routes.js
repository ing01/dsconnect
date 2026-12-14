import { frontendURL } from '../../../../helper/URLHelper';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';

import ReportsWrapper from './components/ReportsWrapper.vue';
import ReportsHub from './ReportsHub.vue';
import Index from './Index.vue';

import AgentReportsIndex from './AgentReportsIndex.vue';
import InboxReportsIndex from './InboxReportsIndex.vue';
import TeamReportsIndex from './TeamReportsIndex.vue';
import LabelReportsIndex from './LabelReportsIndex.vue';

import AgentReportsShow from './AgentReportsShow.vue';
import InboxReportsShow from './InboxReportsShow.vue';
import TeamReportsShow from './TeamReportsShow.vue';
import LabelReportsShow from './LabelReportsShow.vue';

import AgentReports from './AgentReports.vue';
import InboxReports from './InboxReports.vue';
import LabelReports from './LabelReports.vue';
import TeamReports from './TeamReports.vue';
import TicketTimeReports from './TicketTimeReports.vue';
import TicketSlaReports from './TicketSlaReports.vue';
import TicketReports from './TicketReports.vue';
import ChatDetailReports from './ChatDetailReports.vue';
import AiAttendanceReports from './AiAttendanceReports.vue';

import CsatResponses from './CsatResponses.vue';
import BotReports from './BotReports.vue';
import LiveReports from './LiveReports.vue';
import SLAReports from './SLAReports.vue';
import HelpdeskOverview from './HelpdeskOverview.vue';

const meta = {
  featureFlag: FEATURE_FLAGS.REPORTS,
  permissions: ['administrator', 'report_manage'],
};

const oldReportRoutes = [
  {
    path: 'agent',
    name: 'agent_reports',
    meta,
    component: AgentReports,
  },
  {
    path: 'inboxes',
    name: 'inbox_reports',
    meta,
    component: InboxReports,
  },
  {
    path: 'label',
    name: 'label_reports',
    meta,
    component: LabelReports,
  },
  {
    path: 'teams',
    name: 'team_reports',
    meta,
    component: TeamReports,
  },
  {
    // Horas apontadas nos tickets, por nivel de responsavel e por pessoa.
    path: 'ticket_time',
    name: 'ticket_time_reports',
    meta,
    component: TicketTimeReports,
  },
  {
    // Uma linha por ticket, filtravel por cliente, status, responsavel,
    // catalogo e periodo de abertura/fechamento.
    path: 'tickets',
    name: 'ticket_reports',
    meta,
    component: TicketReports,
  },
  {
    // Uma linha por chat (conversa), com espera, duracao, responsavel, ticket e
    // avaliacao - mais o resumo do periodo e a exportacao para Excel.
    path: 'chat_detail',
    name: 'chat_detail_reports',
    meta,
    component: ChatDetailReports,
  },
  {
    // Conversas do Agente de atendimento: resolvidas, repassadas e nao entendidas.
    path: 'ai_attendance',
    name: 'ai_attendance_reports',
    meta,
    component: AiAttendanceReports,
  },
  {
    // Cumprimento do SLA dos tickets, por agente e por Cliente - combinado ou
    // por tipo de relogio (atendimento/estagio/solucao).
    path: 'ticket_sla',
    name: 'ticket_sla_reports',
    meta,
    component: TicketSlaReports,
  },
];

const revisedReportRoutes = [
  {
    path: 'agents_overview',
    name: 'agent_reports_index',
    meta,
    component: AgentReportsIndex,
  },
  {
    path: 'agents/:id',
    name: 'agent_reports_show',
    meta,
    component: AgentReportsShow,
  },

  {
    path: 'inboxes_overview',
    name: 'inbox_reports_index',
    meta,
    component: InboxReportsIndex,
  },
  {
    path: 'inboxes/:id',
    name: 'inbox_reports_show',
    meta,
    component: InboxReportsShow,
  },
  {
    path: 'teams_overview',
    name: 'team_reports_index',
    meta,
    component: TeamReportsIndex,
  },
  {
    path: 'teams/:id',
    name: 'team_reports_show',
    meta,
    component: TeamReportsShow,
  },
  {
    path: 'labels_overview',
    name: 'label_reports_index',
    meta,
    component: LabelReportsIndex,
  },
  {
    path: 'labels/:id',
    name: 'label_reports_show',
    meta,
    component: LabelReportsShow,
  },
];

export default {
  routes: [
    {
      path: frontendURL('accounts/:accountId/reports'),
      component: ReportsWrapper,
      children: [
        {
          path: '',
          redirect: to => {
            return { name: 'reports_hub', params: to.params };
          },
        },
        {
          path: 'hub',
          name: 'reports_hub',
          // Quem so' tem `mood_checkin_manage` (gestor do Humor da equipe)
          // entra no hub, mas la ve apenas o card dele - ver ReportsHub.vue.
          meta: {
            ...meta,
            permissions: [...meta.permissions, 'mood_checkin_manage'],
          },
          component: ReportsHub,
        },
        {
          path: 'overview',
          name: 'account_overview_reports',
          meta,
          component: LiveReports,
        },
        {
          path: 'helpdesk_overview',
          name: 'helpdesk_overview_reports',
          meta,
          component: HelpdeskOverview,
        },
        {
          path: 'conversation',
          name: 'conversation_reports',
          meta,
          component: Index,
        },
        ...oldReportRoutes,
        ...revisedReportRoutes,
        {
          path: 'sla',
          name: 'sla_reports',
          meta,
          component: SLAReports,
        },
        {
          path: 'csat',
          name: 'csat_reports',
          meta,
          component: CsatResponses,
        },
        {
          path: 'bot',
          name: 'bot_reports',
          meta,
          component: BotReports,
        },
      ],
    },
  ],
};
