// OUTSIDER: item "Novidades" do menu (seção Atendimento) com a pílula das novas
import { novidadesState, NOVIDADES_ROUTE } from './novidadesStore';

export const novidadesSidebarItems = (t, accountScopedRoute) => [
  {
    name: 'OutsiderNovidades',
    label: t('OUTSIDER_NOVIDADES.SIDEBAR'),
    icon: 'i-lucide-sparkles',
    navSection: 'atendimento',
    badgeCount: novidadesState.unseen,
    activeOn: ['outsider_novidades_edit'],
    to: accountScopedRoute(NOVIDADES_ROUTE),
  },
];
