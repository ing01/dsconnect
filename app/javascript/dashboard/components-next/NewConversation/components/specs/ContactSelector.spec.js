import { mount, flushPromises } from '@vue/test-utils';
import ContactSelector from '../ContactSelector.vue';
import ComposeConversation from '../../ComposeConversation.vue';

const { holder } = vi.hoisted(() => ({ holder: {} }));

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('@chatwoot/utils', () => ({ debounce: fn => fn }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({ fetchSignatureFlagFromUISettings: () => false }),
}));
vi.mock('dashboard/composables/store', async () => {
  const { computed } = await import('vue');
  return {
    useStore: () => ({ dispatch: vi.fn() }),
    useMapGetter: name =>
      computed(() => (name === 'contacts/getContactById' ? () => null : {})),
  };
});
vi.mock(
  'dashboard/components-next/NewConversation/helpers/composeConversationHelper',
  () => ({
    createContactSearcher: () => () => Promise.resolve(holder.found),
    createNewContact: vi.fn(),
    fetchContactableInboxes: () => Promise.resolve([]),
    processContactableInboxes: list => list,
    mergeInboxDetails: () => [],
  })
);

const CHRISTIAN = {
  id: 3,
  name: 'Christian',
  phoneNumber: '+5518999990000',
  email: 'christian@derco.com',
};

const mountSelector = (props = {}) =>
  mount(ContactSelector, {
    props: {
      contacts: [],
      showContactsDropdown: false,
      isLoading: false,
      isCreatingContact: false,
      showInboxesDropdown: false,
      ...props,
    },
    global: {
      stubs: {
        Button: true,
        TagInput: {
          name: 'TagInput',
          props: ['menuItems'],
          template: '<div />',
        },
      },
    },
  });

describe('ContactSelector: numero e e-mail ao lado do nome', () => {
  it.each([
    [CHRISTIAN, 'Christian (christian@derco.com · +5518999990000)'],
    [{ ...CHRISTIAN, email: null }, 'Christian (+5518999990000)'],
    [{ ...CHRISTIAN, phoneNumber: '' }, 'Christian (christian@derco.com)'],
    [{ id: 3, name: 'Christian' }, 'Christian'],
  ])('no contato escolhido', (contact, expected) => {
    const wrapper = mountSelector({ selectedContact: contact });

    expect(wrapper.text()).toContain(expected);
  });

  it('na lista de sugestoes', () => {
    const wrapper = mountSelector({ contacts: [CHRISTIAN] });

    const [item] = wrapper
      .findComponent({ name: 'TagInput' })
      .props('menuItems');
    expect(item.label).toBe('Christian (christian@derco.com · +5518999990000)');
  });
});

describe('ComposeConversation: o contato escolhido nao perde o numero', () => {
  it.each([
    ['o e-mail (busca por nome)', { email: CHRISTIAN.email }],
    ['o numero (busca por numero)', { phoneNumber: CHRISTIAN.phoneNumber }],
  ])('a sugestao devolve so %s', async (_name, partial) => {
    holder.found = [CHRISTIAN];
    const wrapper = mount(ComposeConversation, {
      global: {
        stubs: {
          Popover: { template: '<div><slot name="content" /><slot /></div>' },
          ComposeNewConversationForm: {
            name: 'ComposeNewConversationForm',
            props: ['selectedContact'],
            template: '<div />',
          },
        },
      },
    });
    const form = () =>
      wrapper.findComponent({ name: 'ComposeNewConversationForm' });

    form().vm.$emit('searchContacts', 'Chris');
    await flushPromises();
    form().vm.$emit('updateSelectedContact', {
      value: 3,
      action: 'contact',
      id: 3,
      name: 'Christian',
      ...partial,
    });
    await flushPromises();

    expect(form().props('selectedContact')).toMatchObject({
      phoneNumber: CHRISTIAN.phoneNumber,
      email: CHRISTIAN.email,
    });
  });
});
