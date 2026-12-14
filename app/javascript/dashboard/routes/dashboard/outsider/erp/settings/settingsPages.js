// OUTSIDER: as páginas das Configurações do ERP. Cada página é uma aba do grupo Configurações (sidebar.js) e mostra
// uma parte do mesmo formulário (ErpSettings.vue). Salvar grava todas as páginas juntas, como antes; aqui só se
// decide em que página cada campo mora, para marcar a página com campo errado ou com alteração não salva.
import { reactive } from 'vue';

export const SETTINGS_PAGES = [
  { name: 'cfg-conexao', key: 'CONNECTION', icon: 'i-lucide-plug' },
  { name: 'cfg-leitura', key: 'READING', icon: 'i-lucide-database' },
  { name: 'cfg-os', key: 'ORDERS', icon: 'i-lucide-wrench' },
  { name: 'cfg-orcamentos', key: 'QUOTES', icon: 'i-lucide-file-text' },
  { name: 'cfg-clientes', key: 'CLIENTS', icon: 'i-lucide-user-plus' },
  // OUTSIDER (Agenda): follow-ups do Mais Prático (gravar no ERP e Reativar)
  { name: 'cfg-followups', key: 'FOLLOWUPS', icon: 'i-lucide-phone-forwarded' },
  { name: 'cfg-mensagens', key: 'MESSAGES', icon: 'i-lucide-send' },
  { name: 'cfg-nextcloud', key: 'NEXTCLOUD', icon: 'i-lucide-cloud' },
];

export const SETTINGS_TAB_NAMES = SETTINGS_PAGES.map(page => page.name);
// endereço antigo (erp/settings) abre a primeira página
export const LEGACY_SETTINGS_TAB = 'settings';

const FIELDS = {
  'cfg-conexao': [
    'enabled',
    'base_url',
    'companies',
    'company_names',
    'device_id',
  ],
  'cfg-leitura': [
    'lookback_days',
    'forward_days',
    'date_type',
    'cache_seconds',
    'orders_enabled',
    'quotes_enabled',
    'quotes_days',
  ],
  'cfg-os': [
    'write_enabled',
    'note_on_change',
    'extra_fields',
    'substatus_options',
    'erp_user_id',
    'user_erp_ids',
    'order_create_enabled',
    'quote_convert_enabled',
    'order_release_enabled',
    'order_companies',
  ],
  'cfg-clientes': ['client_write_enabled'],
  'cfg-followups': [
    'followup_write_enabled',
    'followup_companies',
    'reactivate_days',
  ],
};
const MESSAGE_FIELD =
  /^(quote_email_|quote_reply_to|quote_whatsapp_|os_email_|os_whatsapp_|nf_|contract_|machine_)/;

// a página de um campo do formulário (ou nulo para os campos que não aparecem na tela)
export const pageOfField = field => {
  const direct = Object.keys(FIELDS).find(page => FIELDS[page].includes(field));
  if (direct) return direct;
  if (MESSAGE_FIELD.test(field)) return 'cfg-mensagens';
  if (field.startsWith('nextcloud_')) return 'cfg-nextcloud';
  if (field.startsWith('quote_')) return 'cfg-orcamentos';
  return null;
};

// os documentos da página Mensagens de envio, e o documento de cada campo
export const MESSAGE_DOCS = ['quote', 'os', 'nf', 'contract', 'machine'];
export const docOfField = field =>
  MESSAGE_DOCS.find(doc => field.startsWith(`${doc}_`)) || null;

// lido pelas abas do ERP (ErpIndex): páginas com campo errado e com alteração não salva
export const settingsNav = reactive({ errorPages: [], dirtyPages: [] });

export const pagesOf = fields => [
  ...new Set(fields.map(pageOfField).filter(Boolean)),
];
