import { mount, flushPromises } from '@vue/test-utils';
import { createStore } from 'vuex';
import GalleryView from '../GalleryView.vue';

const attachments = [
  {
    message_id: 1,
    file_type: 'image',
    data_url: 'https://x.test/a.png',
    created_at: 1700000000,
  },
  {
    message_id: 2,
    file_type: 'image',
    data_url: 'https://x.test/b.png',
    created_at: 1700000100,
  },
];

const mountGallery = async () => {
  const store = createStore({
    getters: {
      getCurrentUser: () => ({ id: 1 }),
      'accounts/isRTL': () => false,
    },
  });
  const wrapper = mount(GalleryView, {
    props: {
      attachment: attachments[0],
      allAttachments: attachments,
      show: true,
    },
    global: {
      plugins: [store],
      mocks: { $t: key => key },
      stubs: { Avatar: true, Teleport: true },
    },
    attachTo: document.body,
  });
  await flushPromises();
  return wrapper;
};

describe('GalleryView', () => {
  it('fecha ao clicar no fundo, fora da foto', async () => {
    const wrapper = await mountGallery();
    const backdrop = wrapper.find('[role="dialog"]');

    await backdrop.trigger('mousedown');
    await backdrop.trigger('click');

    expect(wrapper.emitted('close')).toHaveLength(1);
  });

  it('nao fecha ao clicar na foto', async () => {
    const wrapper = await mountGallery();
    const image = wrapper.find('img');

    await image.trigger('mousedown');
    await image.trigger('click');

    expect(wrapper.emitted('close')).toBeUndefined();
  });

  it('nao fecha quando o arrasto comeca na foto e termina no fundo', async () => {
    const wrapper = await mountGallery();
    const backdrop = wrapper.find('[role="dialog"]');

    await wrapper.find('img').trigger('mousedown');
    await backdrop.trigger('click');

    expect(wrapper.emitted('close')).toBeUndefined();
  });

  it('tem o botao de fechar sempre a vista e ele fecha', async () => {
    const wrapper = await mountGallery();
    const closeButton = wrapper.find('button[title="GALLERY_VIEW.CLOSE"]');

    await closeButton.trigger('click');

    expect(wrapper.emitted('close')).toHaveLength(1);
  });
});
