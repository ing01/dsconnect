import { mount } from '@vue/test-utils';
import ImageLightbox from '../ImageLightbox.vue';

const mountLightbox = () =>
  mount(ImageLightbox, {
    props: { attachment: { url: 'https://x.test/a.png', name: 'a.png' } },
    global: { mocks: { $t: key => key } },
    attachTo: document.body,
  });

describe('ImageLightbox', () => {
  it('fecha ao clicar no fundo, fora da foto', async () => {
    const wrapper = mountLightbox();
    const backdrop = wrapper.find('[role="dialog"]');

    await backdrop.trigger('mousedown');
    await backdrop.trigger('click');

    expect(wrapper.emitted('close')).toHaveLength(1);
  });

  it('nao fecha ao clicar na foto, nem ao arrastar e soltar no fundo', async () => {
    const wrapper = mountLightbox();

    await wrapper.find('img').trigger('mousedown');
    await wrapper.find('img').trigger('click');
    await wrapper.find('[role="dialog"]').trigger('click');

    expect(wrapper.emitted('close')).toBeUndefined();
  });

  it('o botao de fechar fica sempre a vista e fecha', async () => {
    const wrapper = mountLightbox();

    await wrapper
      .find('button[title="INTERNAL_CHAT.IMAGE.CLOSE"]')
      .trigger('click');

    expect(wrapper.emitted('close')).toHaveLength(1);
  });
});
