import { mount, flushPromises } from '@vue/test-utils';
import ContactCompaniesField from '../ContactCompaniesField.vue';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/api/companies', () => ({
  default: {
    get: vi.fn(() =>
      Promise.resolve({
        data: {
          payload: [
            { id: 7, name: 'Farinha A' },
            { id: 8, name: 'Farinha B' },
          ],
        },
      })
    ),
    search: vi.fn(),
    create: vi.fn(),
  },
}));

const mountField = modelValue =>
  mount(ContactCompaniesField, {
    props: { modelValue },
    global: { stubs: { CompanyCreateDialog: true } },
  });

// Abre o seletor (o botao do ComboBox, nao o "x" de um chip) e clica na opcao.
const openAndPick = async (wrapper, label) => {
  await wrapper
    .findComponent({ name: 'ComboBox' })
    .find('button')
    .trigger('click');
  await flushPromises();
  const option = wrapper
    .findAll('li button, li')
    .find(el => el.text() === label);
  await option.trigger('click');
};

describe('ContactCompaniesField', () => {
  it('adds a company picked in the list', async () => {
    const wrapper = mountField([]);
    await openAndPick(wrapper, 'Farinha A');

    expect(wrapper.emitted('update:modelValue').at(-1)[0]).toEqual([
      { id: 7, name: 'Farinha A' },
    ]);
  });

  it('adds the same company again after it was removed', async () => {
    const wrapper = mountField([]);
    await openAndPick(wrapper, 'Farinha A');
    await wrapper.setProps({ modelValue: [{ id: 7, name: 'Farinha A' }] });

    await wrapper
      .find('[aria-label="COMPANIES.SELECTOR.REMOVE"]')
      .trigger('click');
    expect(wrapper.emitted('update:modelValue').at(-1)[0]).toEqual([]);
    await wrapper.setProps({ modelValue: [] });

    await openAndPick(wrapper, 'Farinha A');
    expect(wrapper.emitted('update:modelValue').at(-1)[0]).toEqual([
      { id: 7, name: 'Farinha A' },
    ]);
  });
});
