// OUTSIDER (Contatos > Pessoas e Empresas): pessoas (contatos do chat, sem os grupos) e empresas (clientes do ERP) em
// listas separadas; a pessoa leva até a empresa e a empresa volta para a pessoa de onde veio.
import { frontendURL } from 'dashboard/helper/URLHelper';
import PeopleIndex from './PeopleIndex.vue';
import PersonPage from './PersonPage.vue';
import CompaniesIndex from './CompaniesIndex.vue';
import CompanyPage from './CompanyPage.vue';

const meta = { permissions: ['administrator', 'agent'] };

export const routes = [
  {
    path: frontendURL('accounts/:accountId/contatos/pessoas'),
    name: 'outsider_people',
    meta,
    component: PeopleIndex,
  },
  {
    path: frontendURL('accounts/:accountId/contatos/pessoas/:contactId'),
    name: 'outsider_person',
    meta,
    component: PersonPage,
  },
  {
    path: frontendURL('accounts/:accountId/contatos/empresas'),
    name: 'outsider_companies',
    meta,
    component: CompaniesIndex,
  },
  {
    path: frontendURL('accounts/:accountId/contatos/empresas/:company/:code'),
    name: 'outsider_company',
    meta,
    component: CompanyPage,
  },
];
