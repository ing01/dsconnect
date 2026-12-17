import { shallowMount } from '@vue/test-utils';
import { useRoute } from 'vue-router';
import conversationRoutes from 'dashboard/routes/dashboard/conversation/conversation.routes';
import CopilotLauncher from '../CopilotLauncher.vue';

// So' a lista de rotas interessa; a tela e o store trariam o app inteiro.
vi.mock('dashboard/routes/dashboard/conversation/ConversationView.vue', () => ({
  default: {},
}));
vi.mock('dashboard/store', () => ({ default: {} }));
vi.mock('vue-router', async importOriginal => ({
  ...(await importOriginal()),
  useRoute: vi.fn(),
}));
vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({
    uiSettings: { value: {} },
    updateUISettings: vi.fn(),
  }),
}));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: getter => ({
    value: getter === 'getCurrentAccountId' ? 1 : () => true,
  }),
}));

const isShownOn = name => {
  useRoute.mockReturnValue({ name });
  const wrapper = shallowMount(CopilotLauncher, {
    global: { mocks: { $t: key => key } },
  });
  return wrapper.find('.fixed').exists();
};

describe('CopilotLauncher', () => {
  // Tela nova de conversas entra aqui sozinha: se o botao voltar a aparecer
  // nela, este teste acusa.
  it.each(conversationRoutes.routes.map(route => route.name))(
    'nao aparece na tela de conversas %s',
    name => {
      expect(isShownOn(name)).toBe(false);
    }
  );

  it('continua nas demais telas', () => {
    expect(isShownOn('contacts_dashboard_index')).toBe(true);
    expect(isShownOn('tickets_dashboard')).toBe(true);
  });
});
