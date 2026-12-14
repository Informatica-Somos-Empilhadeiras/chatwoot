// OUTSIDER (Agenda): o "Registrar este contato" (ContactLogDialog, montado em OutsiderGlobal.vue) e o "Ligar com
// contexto": quem liga pela Agenda, pela página da pessoa, pelo painel do chat ou por uma tarefa do negócio guarda o
// que estava fazendo (tarefa, follow-up do ERP, retorno, negócio); quando a ligação acaba, a janela abre sozinha com
// esse contexto e a duração da ligação. Também abre a qualquer hora pelo botão Registrar e, em modo "schedule", para
// só marcar um retorno (Agendar).
import { reactive, watch } from 'vue';
import { phone, dial } from '../voice/phone';

export const contactLog = reactive({
  // o que a janela deve abrir (a janela zera depois de ler)
  request: null,
  // ligação feita com contexto, esperando acabar
  pending: null,
  // sobe a cada contato registrado: listas abertas recarregam
  version: 0,
});

const digits = value => String(value || '').replace(/\D/g, '');

// context: { contact, opportunity, taskId, callbackLogId, erp, doc, client, canWrite, title, note, source, mode }
export const openContactLog = context => {
  contactLog.request = { mode: 'record', ...context, at: Date.now() };
};

export const openSchedule = context => {
  contactLog.request = { ...context, mode: 'schedule', at: Date.now() };
};

export const contactLogged = () => {
  contactLog.version += 1;
};

// liga e, quando a ligação acabar, abre o Registrar com o contexto (devolve o erro do telefone, se não ligou)
export const callWithContext = (number, context = {}) => {
  const error = dial(number, {
    deal: context.opportunity
      ? { id: context.opportunity.id, title: context.opportunity.title }
      : null,
  });
  if (!error) {
    contactLog.pending = {
      ...context,
      number: digits(number),
      startedAt: Date.now(),
    };
  }
  return error;
};

// a ligação com contexto acabou: abre o Registrar com quanto tempo falou (ou que não atendeu)
let watching = false;
export const watchCallEnd = () => {
  if (watching) return;
  watching = true;
  watch(
    () => phone.call?.state,
    state => {
      const pending = contactLog.pending;
      if (state !== 'ended' || !pending) return;
      const call = phone.call;
      const same =
        !call?.number ||
        digits(call.number).slice(-8) === pending.number.slice(-8);
      contactLog.pending = null;
      if (!same) return;
      const talk = call?.answeredAt
        ? Math.round((Date.now() - call.answeredAt) / 1000)
        : 0;
      openContactLog({
        ...pending,
        call: {
          number: pending.number,
          answered: !!call?.answeredAt,
          talkSeconds: talk,
          recorded: !!call?.recording,
        },
      });
    }
  );
};

// --- ajudas de exibição usadas pela Agenda, pelo negócio, pela pessoa e pelo painel do ERP

export const DOC_KINDS = {
  quotes: { icon: 'i-lucide-file-text', tone: 'blue', tab: 'orcamentos' },
  orders: { icon: 'i-lucide-wrench', tone: 'amber', tab: 'os' },
  sales: { icon: 'i-lucide-shopping-cart', tone: 'teal', tab: 'pedidos' },
  contracts: {
    icon: 'i-lucide-file-signature',
    tone: 'iris',
    tab: 'contratos',
  },
  rental_invoices: { icon: 'i-lucide-receipt', tone: 'ruby', tab: 'faturas' },
};

export const TONES = {
  blue: 'bg-n-blue-3 text-n-blue-11',
  amber: 'bg-n-amber-3 text-n-amber-11',
  teal: 'bg-n-teal-3 text-n-teal-11',
  iris: 'bg-n-iris-3 text-n-iris-11',
  ruby: 'bg-n-ruby-3 text-n-ruby-11',
  slate: 'bg-n-alpha-2 text-n-slate-11',
};

export const docIcon = kind => DOC_KINDS[kind]?.icon || 'i-lucide-file';
export const docTone = kind => TONES[DOC_KINDS[kind]?.tone || 'slate'];
export const docLabel = (t, kind, numero) =>
  t(`OUTSIDER_AGENDA.DOC.${String(kind || 'other').toUpperCase()}`, {
    number: numero,
  });

// "ERP" | "CRM" | "Telefonia" | "Retorno" (de onde veio o item da Agenda)
export const SOURCE_KEYS = {
  task: 'CRM',
  erp: 'ERP',
  callback: 'CALLBACK',
  call: 'CALL',
  log: 'LOG',
};

// "2026-12-14T14:56:00" (hora local do ERP) e ISO com fuso viram Date
export const toDate = value => (value ? new Date(value) : null);

const startOfDay = (offset = 0) => {
  const date = new Date();
  date.setHours(0, 0, 0, 0);
  date.setDate(date.getDate() + offset);
  return date;
};

export const isOverdue = value => {
  const date = toDate(value);
  return !!date && date < startOfDay(0);
};

// "Hoje" | "Amanhã" | "Ontem" | "09/12" e a hora "14:56"
export const dayLabel = (t, value) => {
  const date = toDate(value);
  if (!date) return '';
  const day = startOfDay(0).getTime();
  const that = new Date(date);
  that.setHours(0, 0, 0, 0);
  const diff = Math.round((that.getTime() - day) / 86400000);
  if (diff === 0) return t('OUTSIDER_CRM.DATES.TODAY');
  if (diff === 1) return t('OUTSIDER_CRM.DATES.TOMORROW');
  if (diff === -1) return t('OUTSIDER_CRM.DATES.YESTERDAY');
  const options =
    date.getFullYear() === new Date().getFullYear()
      ? { day: '2-digit', month: '2-digit' }
      : { day: '2-digit', month: '2-digit', year: 'numeric' };
  return date.toLocaleDateString('pt-BR', options);
};

export const timeLabel = value => {
  const date = toDate(value);
  return date
    ? date.toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' })
    : '';
};

// "AAAA-MM-DD" de hoje + n dias (dia útil: pula sábado e domingo)
export const dateInput = (offset = 0, { workday = false } = {}) => {
  const date = startOfDay(offset);
  if (workday) {
    while ([0, 6].includes(date.getDay())) date.setDate(date.getDate() + 1);
  }
  const month = String(date.getMonth() + 1).padStart(2, '0');
  const day = String(date.getDate()).padStart(2, '0');
  return `${date.getFullYear()}-${month}-${day}`;
};

export const shortDate = value =>
  value
    ? new Date(`${value}T12:00:00`).toLocaleDateString('pt-BR', {
        day: '2-digit',
        month: '2-digit',
      })
    : '';

export const weekdayDate = value =>
  value
    ? new Date(`${value}T12:00:00`).toLocaleDateString('pt-BR', {
        weekday: 'long',
        day: '2-digit',
        month: '2-digit',
      })
    : '';

// a conversa do contato no chat
export const conversationPath = (accountId, displayId) =>
  `/app/accounts/${accountId}/conversations/${displayId}`;

// follow-up do ERP (Outsider::Erp::Followups#item) => contexto do Registrar (só o ABERTO pode ser concluído lá)
export const followupContext = (row, writeCompanies = [], extra = {}) => {
  const open = String(row.status || '').toUpperCase() === 'ABERTO';
  return {
    contact: row.contact || null,
    erp: {
      empresa: row.empresa,
      origem: row.origem,
      codigo_origem: row.codigo_origem,
      sequencia: open ? row.sequencia : undefined,
      serie: row.serie,
      cliente_codigo: row.cliente_codigo,
      cliente: row.cliente,
      kind: row.kind,
    },
    doc: row.kind
      ? { kind: row.kind, empresa: row.empresa, numero: row.codigo_origem }
      : null,
    client: row.cliente_codigo
      ? { empresa: row.empresa, codigo: row.cliente_codigo, nome: row.cliente }
      : null,
    canWrite: open && writeCompanies.includes(row.empresa),
    followupSince: row.inclusao,
    ...extra,
  };
};

// item da Agenda (Outsider::Crm::Agenda) => contexto do Registrar
export const agendaContext = item => ({
  contact: item.contact || null,
  opportunity: item.opportunity || null,
  taskId: item.source === 'task' ? item.task_id : null,
  taskTitle: item.source === 'task' ? item.title : null,
  callbackLogId: item.source === 'callback' ? item.log_id : null,
  erp: item.source === 'erp' ? item.erp : null,
  doc: item.doc || null,
  client: item.client || null,
  canWrite: !!item.can_write,
  followupSince: item.since || null,
});
