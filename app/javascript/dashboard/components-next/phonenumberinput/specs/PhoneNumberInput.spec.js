import { mount, flushPromises } from '@vue/test-utils';
import PhoneNumberInput from '../PhoneNumberInput.vue';

const type = async value => {
  const wrapper = mount(PhoneNumberInput, {
    props: {
      modelValue: '',
      'onUpdate:modelValue': modelValue => wrapper.setProps({ modelValue }),
    },
    global: { directives: { onClickaway: {} } },
  });
  // Comeca no Brasil, escolhido pelo "+55" ja gravado.
  await wrapper.setProps({ modelValue: '+5511999999999' });
  await wrapper.find('input').setValue(value);
  await flushPromises();
  return wrapper;
};

describe('PhoneNumberInput', () => {
  it.each(['61 4000-1111', '(61) 4000.1111', '6140001111', '+55 61 4000-1111'])(
    'aceita %s',
    async value => {
      const wrapper = await type(value);

      expect(wrapper.props('modelValue')).toBe('+556140001111');
      expect(wrapper.find('input').element.value).toBe('6140001111');
      expect(wrapper.find('p').exists()).toBe(false);
    }
  );

  it('continua recusando letras', async () => {
    const wrapper = await type('61 abcd');

    expect(wrapper.find('p').exists()).toBe(true);
  });
});
