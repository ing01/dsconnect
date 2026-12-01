import { mount, flushPromises } from '@vue/test-utils';
import GreetingAttachmentField from '../GreetingAttachmentField.vue';
import { useAlert } from 'dashboard/composables';

const dispatch = vi.fn();
vi.mock('vuex', () => ({ useStore: () => ({ dispatch }) }));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

const ButtonStub = {
  props: ['label', 'disabled', 'isLoading'],
  emits: ['click'],
  template: '<button @click="$emit(\'click\')">{{ label }}</button>',
};

const VIDEO = {
  filename: 'redireciona.mp4',
  content_type: 'video/mp4',
  byte_size: 5 * 1024 * 1024,
  url: 'https://x/redireciona.mp4',
};

const mountField = attachment =>
  mount(GreetingAttachmentField, {
    props: { inboxId: 7, attachment },
    global: { stubs: { NextButton: ButtonStub } },
  });

const chooseFile = async (wrapper, file) => {
  const input = wrapper.find('input[type="file"]');
  Object.defineProperty(input.element, 'files', {
    value: [file],
    configurable: true,
  });
  await input.trigger('change');
  await flushPromises();
};

describe('GreetingAttachmentField', () => {
  beforeEach(() => {
    dispatch.mockReset();
    useAlert.mockReset();
  });

  it('sobe o arquivo escolhido para a caixa', async () => {
    const wrapper = mountField(null);
    const file = new File(['x'], 'video.mp4', { type: 'video/mp4' });

    await chooseFile(wrapper, file);

    expect(dispatch).toHaveBeenCalledWith('inboxes/uploadGreetingAttachment', {
      inboxId: 7,
      file,
    });
  });

  it('recusa arquivo acima de 16 MB sem enviar', async () => {
    const wrapper = mountField(null);
    const file = new File(['x'], 'grande.mp4', { type: 'video/mp4' });
    Object.defineProperty(file, 'size', { value: 17 * 1024 * 1024 });

    await chooseFile(wrapper, file);

    expect(dispatch).not.toHaveBeenCalled();
    expect(useAlert).toHaveBeenCalledWith(
      'INBOX_MGMT.ADD.WEBSITE_CHANNEL.CHANNEL_GREETING_ATTACHMENT.TOO_LARGE'
    );
  });

  it('mostra o video atual e remove', async () => {
    const wrapper = mountField(VIDEO);

    expect(wrapper.find('video').attributes('src')).toBe(VIDEO.url);
    expect(wrapper.text()).toContain('redireciona.mp4');
    expect(wrapper.text()).toContain('(5.0 MB)');

    const removeButton = wrapper
      .findAll('button')
      .find(b => b.text().endsWith('.REMOVE'));
    await removeButton.trigger('click');
    await flushPromises();

    expect(dispatch).toHaveBeenCalledWith(
      'inboxes/deleteGreetingAttachment',
      7
    );
  });
});
