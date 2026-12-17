import { flushPromises, mount } from '@vue/test-utils';
import TicketsAPI from 'dashboard/api/tickets';
import { emitter } from 'shared/helpers/mitt';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import TicketViewers from '../TicketViewers.vue';

vi.mock('dashboard/api/tickets', () => ({
  default: { startViewing: vi.fn(), stopViewing: vi.fn() },
}));

const me = { id: 1, name: 'Eu' };
const ana = { id: 2, name: 'Ana' };

const setHidden = hidden => {
  Object.defineProperty(document, 'hidden', {
    configurable: true,
    get: () => hidden,
  });
  document.dispatchEvent(new Event('visibilitychange'));
};

const montar = () =>
  mount(TicketViewers, {
    props: { ticketId: 10, currentUserId: me.id },
    global: { stubs: { Avatar: true, Icon: true } },
  });

describe('TicketViewers', () => {
  let wrapper;

  beforeEach(() => {
    vi.useFakeTimers();
    TicketsAPI.startViewing.mockReset();
    TicketsAPI.startViewing.mockResolvedValue({ data: { payload: [me, ana] } });
    TicketsAPI.stopViewing.mockReset();
    TicketsAPI.stopViewing.mockResolvedValue({});
  });

  afterEach(() => {
    wrapper.unmount();
    setHidden(false);
    vi.useRealTimers();
  });

  it('mostra so os outros, e renova a presenca a cada 30s', async () => {
    wrapper = montar();
    await flushPromises();

    expect(wrapper.find('button').text()).toBe('1');
    expect(wrapper.text()).toContain('Ana');
    expect(wrapper.text()).not.toContain('Eu');

    await vi.advanceTimersByTimeAsync(30000);
    expect(TicketsAPI.startViewing).toHaveBeenCalledTimes(2);
  });

  it('some quando so eu estou no ticket', async () => {
    TicketsAPI.startViewing.mockResolvedValue({ data: { payload: [me] } });
    wrapper = montar();
    await flushPromises();

    expect(wrapper.find('button').exists()).toBe(false);
  });

  it('atualiza na hora pelo tempo real, so do proprio ticket', async () => {
    TicketsAPI.startViewing.mockResolvedValue({ data: { payload: [me] } });
    wrapper = montar();
    await flushPromises();

    emitter.emit(BUS_EVENTS.TICKET_VIEWERS_CHANGED, {
      ticket_id: 99,
      viewers: [me, ana],
    });
    await flushPromises();
    expect(wrapper.find('button').exists()).toBe(false);

    emitter.emit(BUS_EVENTS.TICKET_VIEWERS_CHANGED, {
      ticket_id: 10,
      viewers: [me, ana],
    });
    await flushPromises();
    expect(wrapper.find('button').text()).toBe('1');
  });

  it('sai da lista com a aba escondida e volta quando ela reaparece', async () => {
    wrapper = montar();
    await flushPromises();

    setHidden(true);
    expect(TicketsAPI.stopViewing).toHaveBeenCalledWith(10);
    await vi.advanceTimersByTimeAsync(60000);
    expect(TicketsAPI.startViewing).toHaveBeenCalledTimes(1);

    setHidden(false);
    expect(TicketsAPI.startViewing).toHaveBeenCalledTimes(2);
  });
});
