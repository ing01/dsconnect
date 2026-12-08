import { mount } from '@vue/test-utils';
import ClientStartPage from '../pages/ClientStartPage.vue';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('vue-router', () => ({
  useRouter: () => ({ replace: vi.fn(), push: vi.fn() }),
}));
vi.mock('dashboard/helper/clientSession', () => ({
  takeClientReturnTo: () => null,
}));

const montar = () =>
  mount(ClientStartPage, {
    global: {
      stubs: {
        Icon: true,
        RouterLink: {
          props: ['to'],
          template: '<a :data-to="to.name"><slot /></a>',
        },
      },
    },
  });

describe('ClientStartPage', () => {
  it('oferece so o chat e os tickets dele', () => {
    const wrapper = montar();

    const destinos = wrapper
      .findAll('a')
      .map(link => link.attributes('data-to'));
    expect(destinos).toEqual(['client_chat', 'client_tickets']);
    expect(wrapper.text()).toContain('CLIENT_AREA.START.MY_TICKETS');
  });

  it('nao deixa o cliente abrir ticket sozinho', () => {
    const wrapper = montar();

    expect(wrapper.text()).not.toContain('OPEN_TICKET');
    expect(wrapper.text()).not.toContain('FULL_PORTAL');
    expect(wrapper.findAll('button')).toHaveLength(0);
  });
});
