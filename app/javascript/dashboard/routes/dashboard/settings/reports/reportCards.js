// Um item por relatorio. Os cards da tela Relatorios (ReportsHub.vue) e as abas de
// cada relatorio (Sidebar.vue) saem desta mesma lista.
export const REPORT_CARDS = [
  {
    key: 'overview',
    icon: 'i-lucide-layout-dashboard',
    titleKey: 'SIDEBAR.REPORTS_OVERVIEW',
    descriptionKey: 'REPORT.HUB.CARDS.OVERVIEW',
    route: 'account_overview_reports',
  },
  {
    key: 'helpdesk_overview',
    icon: 'i-lucide-life-buoy',
    titleKey: 'SIDEBAR.HELPDESK_OVERVIEW',
    descriptionKey: 'REPORT.HUB.CARDS.HELPDESK_OVERVIEW',
    route: 'helpdesk_overview_reports',
  },
  {
    key: 'conversation',
    icon: 'i-lucide-message-square',
    titleKey: 'SIDEBAR.REPORTS_CONVERSATION',
    descriptionKey: 'REPORT.HUB.CARDS.CONVERSATION',
    route: 'conversation_reports',
  },
  {
    key: 'agent',
    icon: 'i-lucide-user',
    titleKey: 'SIDEBAR.REPORTS_AGENT',
    descriptionKey: 'REPORT.HUB.CARDS.AGENT',
    route: 'agent_reports_index',
    detailRoute: 'agent_reports_show',
  },
  {
    key: 'label',
    icon: 'i-lucide-tag',
    titleKey: 'SIDEBAR.REPORTS_LABEL',
    descriptionKey: 'REPORT.HUB.CARDS.LABEL',
    route: 'label_reports_index',
    detailRoute: 'label_reports_show',
  },
  {
    key: 'inbox',
    icon: 'i-lucide-inbox',
    titleKey: 'SIDEBAR.REPORTS_INBOX',
    descriptionKey: 'REPORT.HUB.CARDS.INBOX',
    route: 'inbox_reports_index',
    detailRoute: 'inbox_reports_show',
  },
  {
    key: 'team',
    icon: 'i-lucide-users',
    titleKey: 'SIDEBAR.REPORTS_TEAM',
    descriptionKey: 'REPORT.HUB.CARDS.TEAM',
    route: 'team_reports_index',
    detailRoute: 'team_reports_show',
  },
  {
    key: 'ticket',
    icon: 'i-lucide-ticket',
    titleKey: 'SIDEBAR.REPORTS_TICKET',
    descriptionKey: 'REPORT.HUB.CARDS.TICKET',
    route: 'ticket_reports',
  },
  {
    key: 'ticket_time',
    icon: 'i-lucide-clock-3',
    titleKey: 'SIDEBAR.REPORTS_TICKET_TIME',
    descriptionKey: 'REPORT.HUB.CARDS.TICKET_TIME',
    route: 'ticket_time_reports',
  },
  {
    key: 'ticket_sla',
    icon: 'i-lucide-gauge',
    titleKey: 'SIDEBAR.REPORTS_TICKET_SLA',
    descriptionKey: 'REPORT.HUB.CARDS.TICKET_SLA',
    route: 'ticket_sla_reports',
  },
  {
    key: 'chat_detail',
    icon: 'i-lucide-messages-square',
    titleKey: 'CHAT_DETAIL_REPORTS.TITLE',
    descriptionKey: 'CHAT_DETAIL_REPORTS.HUB_DESC',
    route: 'chat_detail_reports',
  },
  {
    key: 'csat',
    icon: 'i-lucide-star',
    titleKey: 'SIDEBAR.CSAT',
    descriptionKey: 'REPORT.HUB.CARDS.CSAT',
    route: 'csat_reports',
  },
  {
    key: 'sla',
    icon: 'i-lucide-timer',
    titleKey: 'SIDEBAR.REPORTS_SLA',
    descriptionKey: 'REPORT.HUB.CARDS.SLA',
    route: 'sla_reports',
  },
  {
    key: 'ai_attendance',
    icon: 'i-lucide-sparkles',
    titleKey: 'AI_ATTENDANCE_REPORTS.TITLE',
    descriptionKey: 'AI_ATTENDANCE_REPORTS.HUB_DESC',
    route: 'ai_attendance_reports',
  },
  {
    key: 'bot',
    icon: 'i-lucide-bot',
    titleKey: 'SIDEBAR.REPORTS_BOT',
    descriptionKey: 'REPORT.HUB.CARDS.BOT',
    route: 'bot_reports',
  },
  {
    key: 'mood_checkins',
    permissions: ['administrator', 'mood_checkin_manage'],
    icon: 'i-lucide-smile',
    titleKey: 'SIDEBAR.MOOD_CHECKINS',
    descriptionKey: 'REPORT.HUB.CARDS.MOOD_CHECKINS',
    route: 'mood_checkins_index',
  },
  {
    key: 'monthly_satisfaction_surveys',
    icon: 'i-lucide-calendar-check',
    titleKey: 'SIDEBAR.MONTHLY_SATISFACTION_SURVEYS',
    descriptionKey: 'REPORT.HUB.CARDS.MONTHLY_SATISFACTION_SURVEYS',
    route: 'monthly_satisfaction_surveys_index',
  },
];

// Para a barra de abas: cada relatorio aberto ganha a propria aba. Os detalhes (ex.: um
// agente) continuam na aba do relatorio de onde vieram.
export const reportTabItems = (t, accountScopedRoute) =>
  REPORT_CARDS.map(card => ({
    label: t(card.titleKey),
    icon: card.icon,
    to: accountScopedRoute(card.route),
    activeOn: card.detailRoute ? [card.detailRoute] : [],
  }));
