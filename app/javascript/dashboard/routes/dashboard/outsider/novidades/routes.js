// OUTSIDER: página Novidades (todos) e o editor de uma novidade (só administrador)
import { frontendURL } from 'dashboard/helper/URLHelper';
import NovidadesPage from './NovidadesPage.vue';
import NovidadeEditor from './NovidadeEditor.vue';
import { NOVIDADES_ROUTE, NOVIDADES_EDIT_ROUTE } from './novidadesStore';

export const routes = [
  {
    path: frontendURL('accounts/:accountId/novidades'),
    name: NOVIDADES_ROUTE,
    component: NovidadesPage,
    props: true,
    meta: { permissions: ['administrator', 'agent'] },
  },
  {
    path: frontendURL('accounts/:accountId/novidades/:id/editar'),
    name: NOVIDADES_EDIT_ROUTE,
    component: NovidadeEditor,
    props: true,
    meta: { permissions: ['administrator'] },
  },
];
