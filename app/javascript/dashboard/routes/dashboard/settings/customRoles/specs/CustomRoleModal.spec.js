import { flushPromises, mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import CustomRoleModal from '../component/CustomRoleModal.vue';
import pt from 'dashboard/i18n/locale/pt_BR/customRole.json';

const { dispatch } = vi.hoisted(() => ({ dispatch: vi.fn() }));
vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch }),
}));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const mountModal = props =>
  mount(CustomRoleModal, {
    props,
    global: {
      plugins: [createI18n({ legacy: false, locale: 'pt', messages: { pt } })],
      stubs: { 'woot-modal-header': true },
    },
  });

const checked = wrapper =>
  wrapper
    .findAll('input[name="permissions"]')
    .filter(input => input.element.checked)
    .map(input => input.attributes('id'));

const save = async wrapper => {
  await wrapper.find('form').trigger('submit');
  await flushPromises();
  return dispatch.mock.calls[0][1].permissions;
};

describe('CustomRoleModal', () => {
  beforeEach(() => dispatch.mockReset());

  // Perfis gravados com combinacoes que a tela nao montaria hoje.
  it.each([
    [['conversation_manage']],
    [['conversation_view', 'conversation_participating_manage']],
    [['ticket_manage', 'queue_manage', 'commercial_manage']],
  ])('saves %j exactly as it was', async permissions => {
    const wrapper = mountModal({
      mode: 'edit',
      selectedRole: {
        id: 1,
        name: 'Suporte',
        description: 'x',
        permissions,
      },
    });
    await flushPromises();

    expect(checked(wrapper).sort()).toEqual([...permissions].sort());
    expect([...(await save(wrapper))].sort()).toEqual([...permissions].sort());
  });

  it('still checks the other two when "all conversations" is clicked', async () => {
    const wrapper = mountModal({ mode: 'add' });
    await flushPromises();

    await wrapper.find('#conversation_manage').setValue(true);

    expect(checked(wrapper)).toEqual([
      'conversation_manage',
      'conversation_unassigned_manage',
      'conversation_participating_manage',
      'notification_view',
    ]);
  });

  it('creates a copy with the same permissions when duplicating', async () => {
    const wrapper = mountModal({
      mode: 'add',
      selectedRole: {
        name: 'Suporte (cópia)',
        description: 'x',
        permissions: ['conversation_manage'],
      },
    });
    await flushPromises();

    expect(await save(wrapper)).toEqual(['conversation_manage']);
    expect(dispatch.mock.calls[0][0]).toBe('customRole/createCustomRole');
  });

  it('keeps the conversation choices in their own block', async () => {
    const wrapper = mountModal({ mode: 'add' });
    await flushPromises();
    const block = wrapper.find('[data-test="section-conversations"]');

    expect(block.findAll('input').map(input => input.attributes('id'))).toEqual(
      [
        'conversation_manage',
        'conversation_unassigned_manage',
        'conversation_participating_manage',
        'conversation_view',
      ]
    );
    expect(block.find('[data-test="conversation-summary"]').exists()).toBe(
      true
    );
    // Todas as permissoes continuam na tela, uma vez cada.
    expect(wrapper.findAll('input[name="permissions"]')).toHaveLength(23);
  });

  it('checks and unchecks a whole group without touching the others', async () => {
    const wrapper = mountModal({ mode: 'add' });
    await flushPromises();
    const toggle = () =>
      wrapper.find('[data-test="toggle-structure"]').trigger('click');

    await toggle();
    expect(checked(wrapper).sort()).toEqual([
      'department_manage',
      'notification_view',
      'queue_manage',
    ]);
    await toggle();
    expect(checked(wrapper)).toEqual(['notification_view']);
  });
});
