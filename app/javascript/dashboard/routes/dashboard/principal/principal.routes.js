import { frontendURL } from 'dashboard/helper/URLHelper.js';
// Carregada so ao abrir a tela: leva junto o arquivo de novidades (centenas de
// entradas), que nao precisa pesar no carregamento do sistema inteiro.
const PrincipalPage = () => import('./pages/PrincipalPage.vue');

const principalRoutes = {
  routes: [
    {
      path: frontendURL('accounts/:accountId/principal'),
      name: 'principal',
      meta: {
        permissions: ['administrator', 'agent', 'custom_role'],
      },
      component: PrincipalPage,
    },
  ],
};

export default principalRoutes;
