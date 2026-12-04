import { mount, flushPromises } from '@vue/test-utils';
import GifPicker from '../GifPicker.vue';
import ChatGifsAPI from 'dashboard/api/chatGifs';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/api/chatGifs', () => ({ default: { search: vi.fn() } }));

const gif = (id, extra = {}) => ({
  id,
  title: `gif ${id}`,
  url: `https://media1.giphy.com/media/${id}/200.gif`,
  preview_url: `https://media1.giphy.com/media/${id}/100.gif`,
  ...extra,
});

const mountPicker = () =>
  mount(GifPicker, { global: { stubs: { Icon: true } } });

describe('GifPicker', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    ChatGifsAPI.search.mockResolvedValue({
      data: {
        configured: true,
        payload: [gif('a'), gif('b')],
        next_offset: null,
      },
    });
  });

  it('loads trending GIFs on open and emits the picked one', async () => {
    const wrapper = mountPicker();
    await flushPromises();
    expect(ChatGifsAPI.search).toHaveBeenCalledWith({ query: '', offset: 0 });
    const items = wrapper.findAll('[data-test="gif-item"]');
    expect(items).toHaveLength(2);
    await items[1].trigger('click');
    expect(wrapper.emitted('select')[0][0].id).toBe('b');
  });

  it('searches after typing, debounced', async () => {
    vi.useFakeTimers();
    const wrapper = mountPicker();
    await flushPromises();
    await wrapper.find('input').setValue('gato');
    expect(ChatGifsAPI.search).toHaveBeenCalledTimes(1);
    await vi.advanceTimersByTimeAsync(450);
    expect(ChatGifsAPI.search).toHaveBeenLastCalledWith({
      query: 'gato',
      offset: 0,
    });
    vi.useRealTimers();
  });

  it('explains when the Giphy key is missing', async () => {
    ChatGifsAPI.search.mockResolvedValue({
      data: { configured: false, payload: [], next_offset: null },
    });
    const wrapper = mountPicker();
    await flushPromises();
    expect(wrapper.find('[data-test="gif-not-configured"]').exists()).toBe(
      true
    );
  });
});
