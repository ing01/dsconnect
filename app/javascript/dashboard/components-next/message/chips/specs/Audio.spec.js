import { mount } from '@vue/test-utils';
import Audio from '../Audio.vue';

const dataUrl = 'http://localhost/rails/active_storage/blobs/proxy/abc/a.ogg';

const mountAudio = () =>
  mount(Audio, {
    props: { attachment: { dataUrl } },
    global: { stubs: { Icon: true }, mocks: { $t: key => key } },
  });

describe('Audio chip', () => {
  beforeEach(() => vi.useFakeTimers());
  afterEach(() => vi.useRealTimers());

  it('usa a URL como veio, para o navegador reaproveitar o arquivo', () => {
    const audio = mountAudio().find('audio');

    expect(audio.attributes('src')).toBe(dataUrl);
    expect(audio.attributes('preload')).toBe('metadata');
  });

  it('so fura o cache numa nova tentativa depois de falhar', async () => {
    const wrapper = mountAudio();

    await wrapper.find('audio').trigger('error');
    await vi.advanceTimersByTimeAsync(1500);

    expect(wrapper.find('audio').attributes('src')).toContain('?t=');
  });

  it('avisa quando esgota as tentativas', async () => {
    const wrapper = mountAudio();

    for (let attempt = 0; attempt < 4; attempt += 1) {
      // eslint-disable-next-line no-await-in-loop
      await wrapper.find('audio').trigger('error');
      // eslint-disable-next-line no-await-in-loop
      await vi.advanceTimersByTimeAsync(5000);
    }

    expect(wrapper.find('[role="alert"]').exists()).toBe(true);
  });
});
