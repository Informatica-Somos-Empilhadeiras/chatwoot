// OUTSIDER (Contatos > Pessoas e Empresas): os subitens do menu Contatos. "Todos os contatos" e "Ativos" do Chatwoot
// dão lugar a Pessoas (só pessoas, sem grupos) e Empresas (clientes do ERP, quando a integração está ligada e a pessoa
// enxerga o ERP); Segmentos e Etiquetas continuam como estão. O cadastro completo do Chatwoot (notas, histórico, mesclar)
// abre pela página da pessoa.
import { allows } from '../access/accessStore';
import { erpState } from '../erp/erpStore';

const REPLACED = ['All Contacts', 'Active'];

export const contactsChildren = (t, accountScopedRoute, upstream) => [
  {
    name: 'OutsiderPeople',
    label: t('OUTSIDER_AGENDA.PEOPLE.SIDEBAR'),
    icon: 'i-lucide-user-round',
    to: accountScopedRoute('outsider_people'),
    activeOn: [
      'outsider_people',
      'outsider_person',
      'contacts_dashboard_index',
      'contacts_edit',
    ],
  },
  ...(erpState.enabled && allows('erp', 'view')
    ? [
        {
          name: 'OutsiderCompanies',
          label: t('OUTSIDER_AGENDA.COMPANIES.SIDEBAR'),
          icon: 'i-lucide-building-2',
          to: accountScopedRoute('outsider_companies'),
          activeOn: ['outsider_companies', 'outsider_company'],
        },
      ]
    : []),
  ...upstream.filter(item => !REPLACED.includes(item.name)),
];
