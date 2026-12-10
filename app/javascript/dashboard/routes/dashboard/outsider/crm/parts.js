// OUTSIDER (CRM por perfil): as partes do CRM que um perfil de acesso pode esconder (Configurações > Perfis de acesso,
// linhas filhas do CRM). O pós-venda, por exemplo, não usa propostas nem catálogo. Antes de o acesso carregar, nada
// some (accessStore responde "Usa"); a API também recusa o que o perfil fecha (Outsider::Access::ApiGuard).
import { allows } from '../access/accessStore';

const SCREENS = {
  proposals: 'crm_proposals',
  catalog: 'crm_catalog',
  goals: 'crm_goals',
  reports: 'crm_reports',
};

// crmPart('proposals') = vê as propostas; crmPart('proposals', 'use') = cria e envia
export const crmPart = (key, level = 'view') =>
  !SCREENS[key] || allows(SCREENS[key], level);
