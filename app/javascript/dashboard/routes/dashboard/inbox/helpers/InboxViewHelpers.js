export const NOTIFICATION_TYPES_MAPPING = {
  // Sem esta entrada o aviso do Chat Interno aparecia na lista sem icone e
  // sem rotulo - o card cai num par vazio quando o tipo nao esta no mapa.
  INTERNAL_CHAT_MESSAGE: ['i-lucide-messages-square', 'text-n-teal-11'],
  CONVERSATION_MENTION: ['i-lucide-at-sign', 'text-n-blue-11'],
  CONVERSATION_ASSIGNMENT: ['i-lucide-chevrons-right', 'text-n-blue-11'],
  CONVERSATION_CREATION: ['i-lucide-mail-plus', 'text-n-blue-11'],
  PARTICIPATING_CONVERSATION_NEW_MESSAGE: [
    'i-lucide-message-square-plus',
    'text-n-blue-11',
  ],
  ASSIGNED_CONVERSATION_NEW_MESSAGE: [
    'i-lucide-message-square-plus',
    'text-n-blue-11',
  ],
  SLA_MISSED_FIRST_RESPONSE: ['i-lucide-heart-crack', 'text-n-ruby-11'],
  SLA_MISSED_NEXT_RESPONSE: ['i-lucide-heart-crack', 'text-n-ruby-11'],
  SLA_MISSED_RESOLUTION: ['i-lucide-heart-crack', 'text-n-ruby-11'],
  SUGGESTION_CREATED: ['i-lucide-lightbulb', 'text-n-amber-11'],
  ARTICLE_PUBLISHED: ['i-lucide-file-text', 'text-n-teal-11'],
  PORTAL_CREATED: ['i-lucide-book-open', 'text-n-teal-11'],
  TICKET_TRIAGE_PENDING: ['i-lucide-inbox', 'text-n-amber-11'],
  TICKET_CUSTOMER_COMMUNICATION_RECEIVED: [
    'i-lucide-message-circle-reply',
    'text-n-blue-11',
  ],
  TICKET_PROPOSAL_ANSWERED: ['i-lucide-file-check', 'text-n-teal-11'],
  TICKET_CHILD_COMPLETED: ['i-lucide-circle-check-big', 'text-n-teal-11'],
  TICKET_IMPEDIMENT_RELEASED: ['i-lucide-lock-open', 'text-n-teal-11'],
  SUGGESTION_BLOCKED: ['i-lucide-octagon-alert', 'text-n-ruby-11'],
  TICKET_MENTION: ['i-lucide-at-sign', 'text-n-blue-11'],
};
