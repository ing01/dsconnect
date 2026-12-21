import { mount } from '@vue/test-utils';
import { ref } from 'vue';
import WhatsappChangeNotice from '../WhatsappChangeNotice.vue';
import { useMessageContext } from '../../provider.js';

vi.mock('../../provider.js', () => ({ useMessageContext: vi.fn() }));

const montar = attributes => {
  useMessageContext.mockReturnValue({ contentAttributes: ref(attributes) });
  return mount(WhatsappChangeNotice);
};

describe('WhatsappChangeNotice', () => {
  it('nao aparece em mensagem sem mudanca', () => {
    expect(montar({}).find('div').exists()).toBe(false);
  });

  it('mostra o texto anterior da mensagem editada', () => {
    const texto = montar({ editHistory: [{ content: 'preco 10' }] }).text();

    expect(texto).toContain('preco 10');
  });

  it('avisa que foi apagada no WhatsApp', () => {
    expect(
      montar({ deletedOnWhatsapp: true }).find('.i-lucide-trash-2').exists()
    ).toBe(true);
  });
});
