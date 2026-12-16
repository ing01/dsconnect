import { AVAILABLE_CUSTOM_ROLE_PERMISSIONS } from 'dashboard/constants/permissions';
import {
  AGENT_PRESET_PERMISSIONS,
  PERMISSION_GROUPS,
  SENSITIVE_PERMISSIONS,
  conversationAccess,
  conversationWarnings,
  groupedPermissions,
  selectableInGroup,
} from '../permissionCatalog';
import pt from 'dashboard/i18n/locale/pt_BR/customRole.json';
import en from 'dashboard/i18n/locale/en/customRole.json';

describe('permissionCatalog', () => {
  const grouped = PERMISSION_GROUPS.flatMap(group => group.permissions);

  it('shows every existing permission exactly once', () => {
    expect([...grouped].sort()).toEqual(
      [...AVAILABLE_CUSTOM_ROLE_PERMISSIONS].sort()
    );
  });

  it('has a name and a description for every permission', () => {
    [pt, en].forEach(({ CUSTOM_ROLE }) => {
      grouped.forEach(permission => {
        const key = permission.toUpperCase();
        expect(CUSTOM_ROLE.PERMISSIONS[key]).toBeTruthy();
        expect(CUSTOM_ROLE.PERMISSION_HELP[key]).toBeTruthy();
      });
    });
  });

  it('keeps the agent preset free of sensitive permissions', () => {
    AGENT_PRESET_PERMISSIONS.forEach(permission => {
      expect(grouped).toContain(permission);
      expect(SENSITIVE_PERMISSIONS).not.toContain(permission);
    });
  });

  it('leaves "view only" out of the group selection', () => {
    expect(selectableInGroup(PERMISSION_GROUPS[0])).not.toContain(
      'conversation_view'
    );
  });

  it('describes what the person sees and whether they can reply', () => {
    expect(conversationAccess([])).toEqual({ scope: 'none', canReply: false });
    expect(conversationAccess(['conversation_view'])).toEqual({
      scope: 'all',
      canReply: false,
    });
    expect(conversationAccess(['conversation_participating_manage'])).toEqual({
      scope: 'participating',
      canReply: true,
    });
    expect(
      conversationAccess([
        'conversation_view',
        'conversation_unassigned_manage',
      ])
    ).toEqual({ scope: 'all', canReply: true });
  });

  it('warns about combinations that do not do what they seem', () => {
    expect(
      conversationWarnings(['conversation_view', 'conversation_manage'])
    ).toEqual(['view_with_manage']);
    expect(
      conversationWarnings([
        'conversation_unassigned_manage',
        'conversation_participating_manage',
      ])
    ).toEqual(['unassigned_with_participating']);
    expect(
      conversationWarnings([
        'conversation_manage',
        'conversation_unassigned_manage',
        'conversation_participating_manage',
      ])
    ).toEqual([]);
  });

  it('groups only what the profile has', () => {
    expect(groupedPermissions(['queue_manage', 'agenda_manage'])).toEqual([
      { key: 'work', permissions: ['agenda_manage'] },
      { key: 'structure', permissions: ['queue_manage'] },
    ]);
  });
});
