import { mount, flushPromises } from '@vue/test-utils';
import TicketModuleVersionDialog from '../TicketModuleVersionDialog.vue';
import {
  askModuleVersion,
  answerModuleVersion,
} from 'dashboard/store/utils/moduleVersionPrompt';

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

const holder = { opened: 0, closed: 0 };

const mountDialog = () =>
  mount(TicketModuleVersionDialog, {
    global: {
      stubs: {
        Dialog: {
          props: ['disableConfirmButton'],
          emits: ['confirm', 'close'],
          methods: {
            open() {
              holder.opened += 1;
            },
            close() {
              holder.closed += 1;
              this.$emit('close');
            },
          },
          template:
            '<div><slot /><button data-testid="confirm" :disabled="disableConfirmButton" @click="$emit(\'confirm\')" /><button data-testid="cancel" @click="close" /></div>',
        },
      },
    },
  });

const ticket = (extra = {}) => ({
  id: 1,
  display_id: 38090,
  title: 'Ajustar relatorio',
  ...extra,
});

describe('TicketModuleVersionDialog', () => {
  beforeEach(() => {
    holder.opened = 0;
    holder.closed = 0;
    answerModuleVersion(null);
  });

  it('abre quando a pergunta chega', async () => {
    const wrapper = mountDialog();

    askModuleVersion(ticket());
    await flushPromises();

    expect(holder.opened).toBe(1);
    expect(wrapper.find('[data-testid="module-version-input"]').exists()).toBe(
      true
    );
  });

  it('o botao fica desabilitado enquanto o campo esta vazio', async () => {
    const wrapper = mountDialog();
    askModuleVersion(ticket());
    await flushPromises();

    expect(
      wrapper.find('[data-testid="confirm"]').attributes('disabled')
    ).toBeDefined();

    await wrapper.find('[data-testid="module-version-input"]').setValue('   ');
    expect(
      wrapper.find('[data-testid="confirm"]').attributes('disabled')
    ).toBeDefined();

    await wrapper
      .find('[data-testid="module-version-input"]')
      .setValue('DS Vendas: 2026.12.3');
    expect(
      wrapper.find('[data-testid="confirm"]').attributes('disabled')
    ).toBeUndefined();
  });

  it('confirmar devolve o texto sem as pontas e fecha a janela', async () => {
    const wrapper = mountDialog();
    const answer = askModuleVersion(ticket());
    await flushPromises();

    await wrapper
      .find('[data-testid="module-version-input"]')
      .setValue('  DS Vendas: 2026.12.3 ');
    await wrapper.find('[data-testid="confirm"]').trigger('click');

    await expect(answer).resolves.toBe('DS Vendas: 2026.12.3');
    expect(holder.closed).toBe(1);
  });

  it('cancelar equivale a desistir: a resposta e nula', async () => {
    const wrapper = mountDialog();
    const answer = askModuleVersion(ticket());
    await flushPromises();

    await wrapper.find('[data-testid="cancel"]').trigger('click');

    await expect(answer).resolves.toBeNull();
  });

  it('volta preenchida com a versao que o ticket ja tem', async () => {
    const wrapper = mountDialog();
    askModuleVersion(ticket({ module_version: 'Financas: 5.1' }));
    await flushPromises();

    expect(
      wrapper.find('[data-testid="module-version-input"]').element.value
    ).toBe('Financas: 5.1');
  });
});
