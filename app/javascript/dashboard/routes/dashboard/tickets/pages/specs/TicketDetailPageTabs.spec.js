import { reactive, ref } from 'vue';
import { shallowMount, flushPromises } from '@vue/test-utils';
import TicketDetailPage from '../TicketDetailPage.vue';
import TicketCommunicationTab from '../../components/detail/TicketCommunicationTab.vue';
import TicketOverviewTab from '../../components/detail/TicketOverviewTab.vue';
import TabBar from 'dashboard/components-next/tabbar/TabBar.vue';

// A tela do ticket fica guardada entre abas: um aviso clicado precisa leva-la a aba
// Comunicacao mesmo ja estando montada.
const holder = vi.hoisted(() => ({}));

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('vue-router', () => ({
  useRoute: () => holder.route,
  useRouter: () => holder.router,
}));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => ({ value: {} }),
  useStore: () => ({
    dispatch: (...args) => holder.dispatch(...args),
    getters: {},
    state: { tickets: { comments: {} } },
  }),
}));
vi.mock('../../composables/useTicketDetail', () => ({
  useTicketDetail: () =>
    new Proxy(
      { reload: (...args) => holder.reload(...args) },
      {
        get: (target, name) => {
          if (name in target) return target[name];
          if (name === 'ticket') return holder.ticket;
          return ref(name === 'isLoading' ? false : []);
        },
      }
    ),
}));

const montar = (query = {}) => {
  holder.route = reactive({
    name: 'ticket_detail',
    params: { accountId: '1', ticketId: '7' },
    query,
    fullPath: '/tickets/7',
  });
  holder.router = { push: vi.fn(), replace: vi.fn() };
  holder.dispatch = vi.fn(() => Promise.resolve());
  holder.reload = vi.fn();
  holder.ticket = ref({ id: 7, display_id: 70, conversations: [] });
  return shallowMount(TicketDetailPage);
};

const navegar = async (query, extra = {}) => {
  Object.assign(holder.route, {
    name: 'ticket_detail',
    query,
    fullPath: `/tickets/${holder.route.params.ticketId}?${new URLSearchParams(query)}`,
    ...extra,
  });
  await flushPromises();
};

const naComunicacao = wrapper =>
  wrapper.findComponent(TicketCommunicationTab).exists();
const comentariosBuscados = () =>
  holder.dispatch.mock.calls.filter(
    ([name]) => name === 'tickets/fetchComments'
  );

describe('TicketDetailPage - aba pedida pelo link', () => {
  it('abre direto na Comunicacao', () => {
    expect(naComunicacao(montar({ tab: 'communication' }))).toBe(true);
  });

  it('ja montada, o aviso leva a Comunicacao e busca o texto novo', async () => {
    const wrapper = montar();
    expect(wrapper.findComponent(TicketOverviewTab).exists()).toBe(true);

    await navegar({ tab: 'communication' });

    expect(naComunicacao(wrapper)).toBe(true);
    expect(comentariosBuscados()).toEqual([['tickets/fetchComments', '7']]);
    expect(holder.reload).toHaveBeenCalled();
  });

  it('volta para a Comunicacao quando o aviso vem de outra tela', async () => {
    const wrapper = montar({ tab: 'communication' });
    await navegar({}, { name: 'inbox_view', fullPath: '/inbox-view' });
    wrapper.findComponent(TabBar).vm.$emit('tabChanged', { value: 'history' });
    await flushPromises();

    await navegar({ tab: 'communication' });

    expect(naComunicacao(wrapper)).toBe(true);
  });

  it('fora da tela do ticket, nao mexe em nada', async () => {
    const wrapper = montar();

    await navegar(
      { tab: 'communication' },
      { name: 'inbox_view', fullPath: '/inbox-view?tab=communication' }
    );

    expect(naComunicacao(wrapper)).toBe(false);
    expect(holder.reload).not.toHaveBeenCalled();
  });

  it('trocar de aba na mao atualiza o endereco, sem buscar de novo', async () => {
    const wrapper = montar({ tab: 'communication', channel: 'customer' });

    wrapper.findComponent(TabBar).vm.$emit('tabChanged', { value: 'history' });
    await flushPromises();

    expect(holder.router.replace).toHaveBeenCalledWith({
      query: { tab: 'history', channel: undefined },
    });
    await navegar({ tab: 'history' });
    expect(holder.reload).not.toHaveBeenCalled();
  });

  it('sem aba no endereco, trocar na mao nao escreve nele', async () => {
    const wrapper = montar();

    wrapper.findComponent(TabBar).vm.$emit('tabChanged', { value: 'history' });
    await flushPromises();

    expect(holder.router.replace).not.toHaveBeenCalled();
  });
});
