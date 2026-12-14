// OUTSIDER: seções do CRM (Negócios, Tarefas, Propostas, Catálogo, Metas, Relatórios, Configurações). Aparecem como
// subitens do CRM no menu lateral do Chatwoot e decidem o que a tela do CRM mostra (rota crm/:tab). Propostas, Catálogo,
// Metas e Relatórios somem quando o perfil de acesso fecha a parte (parts.js).
import { crmPart } from './parts';

export const CRM_ROUTE = 'outsider_crm';

const SECTIONS = [
  { key: 'opportunities', icon: 'i-lucide-kanban' },
  // OUTSIDER (Agenda): a chave continua 'tasks' (rota crm/tasks e lembretes); o nome na tela é Agenda
  { key: 'tasks', icon: 'i-lucide-calendar-clock' },
  { key: 'proposals', icon: 'i-lucide-file-text' },
  { key: 'catalog', icon: 'i-lucide-package' },
  { key: 'goals', icon: 'i-lucide-target' },
  { key: 'reports', icon: 'i-lucide-chart-column' },
  { key: 'settings', icon: 'i-lucide-settings-2' },
];

// Configurações: administrador e gestor de unidade (pipelines e membros das suas unidades)
export const canConfigure = access =>
  access.administrator || access.units.some(unit => unit.role === 'manager');

export const crmSections = access =>
  SECTIONS.filter(
    section =>
      (section.key !== 'settings' || canConfigure(access)) &&
      crmPart(section.key)
  ).map(section => ({
    ...section,
    label: `OUTSIDER_CRM.TABS.${section.key.toUpperCase()}`,
  }));
