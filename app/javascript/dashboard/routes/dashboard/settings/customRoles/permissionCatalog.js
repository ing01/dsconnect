// So' a forma de APRESENTAR as permissoes de um perfil de acesso. As chaves sao as mesmas de
// `constants/permissions.js` e do `CustomRole::PERMISSIONS`: nada aqui cria, remove ou renomeia
// permissao (o spec confere que todas aparecem, uma vez cada).
export const PERMISSION_GROUPS = [
  {
    key: 'service',
    permissions: [
      'conversation_manage',
      'conversation_unassigned_manage',
      'conversation_participating_manage',
      'conversation_view',
      'conversation_panel_view',
      'notification_view',
      'internal_chat_manage',
    ],
  },
  {
    key: 'clients',
    permissions: [
      'contact_manage',
      'company_manage',
      'client_credentials_manage',
      'client_billing_manage',
      'commercial_manage',
    ],
  },
  {
    key: 'work',
    permissions: [
      'ticket_manage',
      'ticket_cancel',
      'suggestion_manage',
      'project_manage',
      'implementation_report_manage',
      'agenda_manage',
    ],
  },
  {
    key: 'content',
    permissions: [
      'report_manage',
      'mood_checkin_manage',
      'knowledge_base_manage',
    ],
  },
  {
    key: 'structure',
    permissions: ['department_manage', 'queue_manage'],
  },
];

// As quatro que decidem QUAIS conversas a pessoa ve: a tela as mostra num bloco proprio.
export const CONVERSATION_CHOICES = [
  'conversation_manage',
  'conversation_unassigned_manage',
  'conversation_participating_manage',
  'conversation_view',
];

// O grupo dividido no que a tela desenha: as de conversa a parte, o resto junto.
export const groupSections = group => {
  const choices = group.permissions.filter(p =>
    CONVERSATION_CHOICES.includes(p)
  );
  if (!choices.length) {
    return [{ key: group.key, permissions: group.permissions }];
  }

  return [
    { key: 'conversations', permissions: choices },
    {
      key: 'others',
      permissions: group.permissions.filter(p => !choices.includes(p)),
    },
  ];
};

export const SENSITIVE_PERMISSIONS = [
  'client_credentials_manage',
  'client_billing_manage',
  'commercial_manage',
  'ticket_cancel',
];

// As telas que o Agente padrao abre.
export const AGENT_PRESET_PERMISSIONS = [
  'conversation_manage',
  'conversation_unassigned_manage',
  'conversation_participating_manage',
  'notification_view',
  'internal_chat_manage',
  'contact_manage',
  'company_manage',
  'ticket_manage',
  'project_manage',
  'implementation_report_manage',
  'agenda_manage',
];

// O que "marcar todas" do grupo marca: "apenas visualizar" fica de fora, porque junto com as
// outras de conversa ela deixa de ser somente leitura.
export const selectableInGroup = group =>
  group.permissions.filter(permission => permission !== 'conversation_view');

// Espelha o PermissionFilterService (o que a lista mostra) e o `isConversationViewOnly`.
export const conversationAccess = permissions => {
  const has = permission => permissions.includes(permission);
  const canReply =
    has('conversation_manage') ||
    has('conversation_unassigned_manage') ||
    has('conversation_participating_manage');

  let scope = 'none';
  if (has('conversation_manage') || has('conversation_view')) scope = 'all';
  else if (has('conversation_unassigned_manage')) scope = 'unassigned';
  else if (has('conversation_participating_manage')) scope = 'participating';

  return { scope, canReply };
};

export const conversationWarnings = permissions => {
  const has = permission => permissions.includes(permission);
  const { scope, canReply } = conversationAccess(permissions);
  const warnings = [];

  if (has('conversation_view') && canReply) warnings.push('view_with_manage');
  if (scope === 'unassigned' && has('conversation_participating_manage')) {
    warnings.push('unassigned_with_participating');
  }

  return warnings;
};

export const groupedPermissions = permissions =>
  PERMISSION_GROUPS.map(group => ({
    key: group.key,
    permissions: group.permissions.filter(permission =>
      permissions.includes(permission)
    ),
  })).filter(group => group.permissions.length);
