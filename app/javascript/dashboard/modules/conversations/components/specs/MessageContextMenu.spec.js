import { shallowMount } from '@vue/test-utils';
import { createStore } from 'vuex';
import MessageContextMenu from '../MessageContextMenu.vue';
import { emitter } from 'shared/helpers/mitt';
import { BUS_EVENTS } from 'shared/constants/busEvents';

const updateUISettings = vi.fn();

vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({ updateUISettings }),
}));

const buildStore = ({ captainEnabled = true } = {}) =>
  createStore({
    getters: {
      'accounts/getAccount': () => () => ({ locale: 'pt_BR' }),
      getCurrentAccountId: () => 1,
      getUISettings: () => ({}),
      'accounts/isFeatureEnabledonAccount': () => () => captainEnabled,
    },
  });

const mountMenu = ({ captainEnabled, content = 'Como emito a nota?' } = {}) =>
  shallowMount(MessageContextMenu, {
    props: {
      message: { id: 10, conversation_id: 3, content },
      isOpen: true,
      enabledOptions: { copy: !!content },
      contextMenuPosition: { x: 0, y: 0 },
    },
    global: {
      plugins: [buildStore({ captainEnabled })],
      mocks: { $t: key => key },
      stubs: {
        ContextMenu: { template: '<div><slot /></div>' },
        'woot-modal': true,
        'woot-delete-modal': true,
        MenuItem: {
          name: 'MenuItem',
          props: ['option'],
          emits: ['click'],
          template: '<button @click="$emit(\'click\', $event)" />',
        },
      },
    },
  });

const askItem = wrapper =>
  wrapper
    .findAllComponents({ name: 'MenuItem' })
    .find(
      item =>
        item.props('option').label === 'CONVERSATION.CONTEXT_MENU.ASK_COPILOT'
    );

describe('MessageContextMenu - Perguntar ao DueBot', () => {
  beforeEach(() => updateUISettings.mockReset());

  it('opens the DueBot panel and sends the message text', async () => {
    const asked = vi.fn();
    emitter.on(BUS_EVENTS.ASK_COPILOT, asked);
    const wrapper = mountMenu();

    await askItem(wrapper).trigger('click');

    expect(updateUISettings).toHaveBeenCalledWith({
      is_contact_sidebar_open: false,
      is_copilot_panel_open: true,
    });
    expect(asked).toHaveBeenCalledWith('Como emito a nota?');
    expect(wrapper.emitted('close')).toBeTruthy();
    emitter.off(BUS_EVENTS.ASK_COPILOT, asked);
  });

  it('is hidden when the DueBot is not enabled on the account', () => {
    expect(askItem(mountMenu({ captainEnabled: false }))).toBeUndefined();
  });

  it('is hidden for messages without text', () => {
    expect(askItem(mountMenu({ content: '' }))).toBeUndefined();
  });
});
