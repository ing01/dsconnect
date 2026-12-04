// As planilhas que a aba Exportar oferece (Configuracoes > Dados > Exportar).
// `filters` diz quais filtros cada uma mostra; o servidor so' aceita os mesmos
// (DataExport::FILTERS_BY_KIND) e descarta o resto.
export const EXPORT_KINDS = [
  {
    key: 'companies',
    icon: 'i-lucide-building-2',
    filters: ['period', 'status'],
  },
  { key: 'contacts', icon: 'i-lucide-users', filters: ['period'] },
  {
    key: 'tickets',
    icon: 'i-lucide-ticket',
    filters: ['period', 'status', 'team'],
  },
  {
    key: 'conversations',
    icon: 'i-lucide-messages-square',
    filters: ['period', 'status', 'inbox'],
  },
  {
    key: 'projects',
    icon: 'i-lucide-folder-kanban',
    filters: ['period', 'status'],
  },
  { key: 'team', icon: 'i-lucide-user-cog', filters: [] },
];

// Os valores de "situacao" de cada tipo, como o servidor os valida.
export const STATUS_VALUES = {
  companies: ['active', 'inactive'],
  tickets: ['open', 'resolved', 'closed', 'cancelled'],
  conversations: ['open', 'resolved', 'pending', 'snoozed'],
  projects: ['active', 'completed', 'cancelled'],
};

export const emptyFilters = () => ({
  createdFrom: '',
  createdTo: '',
  status: '',
  teamId: '',
  inboxId: '',
});

/**
 * Os filtros preenchidos no formato da API. So' vai o que o tipo mostra e que
 * tem valor - filtro de outro tipo ou em branco nem sai da tela.
 */
export const buildFilters = (kind, form) => {
  const shown = EXPORT_KINDS.find(item => item.key === kind)?.filters || [];
  const filters = {};
  if (shown.includes('period')) {
    if (form.createdFrom) filters.created_from = form.createdFrom;
    if (form.createdTo) filters.created_to = form.createdTo;
  }
  if (shown.includes('status') && form.status) filters.status = form.status;
  if (shown.includes('team') && form.teamId) filters.team_id = form.teamId;
  if (shown.includes('inbox') && form.inboxId) filters.inbox_id = form.inboxId;
  return filters;
};

export const isActiveExport = item =>
  item.status === 'pending' || item.status === 'processing';

export const POLL_EXPORTS_MS = 4000;
