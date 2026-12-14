<script setup>
// OUTSIDER (Agenda): CRM > Agenda (antes Tarefas). Uma lista só de quem ligar e quando: tarefas dos negócios,
// retornos marcados no Registrar, follow-ups abertos do ERP (do vendedor, pelo código do ERP da pessoa) e ligações
// perdidas; Reativar = clientes que pararam de comprar; Concluídas = o que foi feito nos últimos 30 dias. Ligar abre o
// "Registrar este contato" quando a ligação acaba. Quem não é gestor vê só o que é seu.
import { ref, computed, watch, onMounted } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import AgendaAPI from 'dashboard/api/outsider/agenda';
import CrmAPI from 'dashboard/api/outsider/crm';
import Button from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import OpportunityDrawer from '../crm/components/OpportunityDrawer.vue';
import OpportunityDialog from '../crm/components/OpportunityDialog.vue';
import AgendaDetail from './AgendaDetail.vue';
import { useCrmChanges } from '../crm/live';
import { refreshMyTasks } from '../crm/crmStore';
import { companyName } from '../erp/erpStore';
import { formatPhone } from '../voice/format';
import { errorMessage, formatMoneyShort } from '../crm/helpers';
import {
  agendaContext,
  contactLog,
  dayLabel,
  docIcon,
  docLabel,
  docTone,
  isOverdue,
  openContactLog,
  openSchedule,
  timeLabel,
  TONES,
} from './contactLog';
import { useContactActions } from './contactActions';

const props = defineProps({
  access: { type: Object, required: true },
  pipelines: { type: Array, required: true },
});

const { t } = useI18n();
const store = useStore();
const agents = useMapGetter('agents/getAgents');
const actions = useContactActions();

const VIEWS = ['overdue', 'today', 'week', 'open', 'reactivate', 'done'];
const view = ref('today');
const assignee = ref('me');
const source = ref('');
const search = ref('');
const loading = ref(false);
const items = ref([]);
const counts = ref({});
const erp = ref({});
const reactivation = ref(null);
const selected = ref(null);
const loadedAt = ref(null);
const drawerRef = ref(null);
const dialogRef = ref(null);
let sequence = 0;

const manager = computed(
  () =>
    props.access.administrator ||
    props.access.units.some(unit => unit.role === 'manager')
);

const assigneeOptions = computed(() => [
  { value: 'me', label: t('OUTSIDER_AGENDA.FILTERS.MINE') },
  ...(manager.value
    ? [
        { value: 'all', label: t('OUTSIDER_AGENDA.FILTERS.ALL') },
        ...agents.value.map(agent => ({ value: agent.id, label: agent.name })),
      ]
    : []),
]);

const SOURCES = ['', 'task', 'erp', 'callback', 'call'];

const viewCount = key => {
  if (key === 'reactivate') return reactivation.value?.items?.length ?? null;
  if (key === 'done') return null;
  return counts.value[key] ?? null;
};

const matches = (item, q) =>
  [
    item.contact?.name,
    item.client?.nome,
    item.title,
    item.note,
    item.cliente,
    item.contact?.phone_number,
    item.doc ? String(item.doc.numero) : '',
    item.opportunity?.code,
  ]
    .filter(Boolean)
    .some(value => String(value).toLowerCase().includes(q));

const rows = computed(() => {
  const q = search.value.trim().toLowerCase();
  if (view.value === 'reactivate') {
    const list = reactivation.value?.items || [];
    return q ? list.filter(item => matches(item, q)) : list;
  }
  return items.value.filter(
    item =>
      (!source.value || item.source === source.value) &&
      (!q || matches(item, q))
  );
});

const summary = computed(() => {
  if (view.value === 'reactivate') {
    const days = reactivation.value?.days;
    return days ? t('OUTSIDER_AGENDA.REACTIVATE.SUMMARY', { days }) : '';
  }
  const by = key => items.value.filter(item => item.source === key).length;
  return [
    t('OUTSIDER_AGENDA.SUMMARY.TOTAL', { count: items.value.length }),
    `CRM ${by('task') + by('callback')}`,
    erp.value.enabled ? `ERP ${by('erp')}` : '',
    by('call')
      ? t('OUTSIDER_AGENDA.SUMMARY.MISSED', { count: by('call') })
      : '',
  ]
    .filter(Boolean)
    .join(' · ');
});

const updatedText = computed(() =>
  loadedAt.value
    ? t('OUTSIDER_AGENDA.SUMMARY.UPDATED', { time: timeLabel(loadedAt.value) })
    : ''
);

const load = async ({ silent = false } = {}) => {
  sequence += 1;
  const mine = sequence;
  if (!silent) loading.value = true;
  try {
    if (view.value === 'reactivate') {
      const { data } = await AgendaAPI.reactivate({
        mine: assignee.value === 'me' ? 1 : 0,
      });
      if (mine === sequence) reactivation.value = data;
    } else {
      const { data } = await AgendaAPI.agenda({
        view: view.value,
        assignee: assignee.value,
      });
      if (mine !== sequence) return;
      items.value = data.items;
      counts.value = data.counts || {};
      erp.value = data.erp || {};
      if (selected.value)
        selected.value =
          data.items.find(item => item.key === selected.value.key) || null;
    }
    loadedAt.value = new Date().toISOString();
  } catch (error) {
    if (mine === sequence) useAlert(errorMessage(t, error));
  } finally {
    if (mine === sequence) loading.value = false;
  }
};

watch([view, assignee], () => {
  selected.value = null;
  load();
});

// alguém registrou um contato (aqui ou em outra tela): a lista acompanha
watch(
  () => contactLog.version,
  () => {
    load({ silent: true });
    refreshMyTasks();
  }
);

useCrmChanges(changes => {
  if (changes.some(change => change.kind !== 'config')) load({ silent: true });
});

onMounted(() => {
  load();
  if (!agents.value.length) store.dispatch('agents/get');
});

// --- linha
const who = item =>
  item.contact?.name ||
  item.client?.nome ||
  item.cliente ||
  formatPhone(item.number) ||
  '—';

const place = item => {
  const unit = item.client?.empresa || item.empresa;
  return [
    unit ? companyName(unit) : '',
    formatPhone(item.contact?.phone_number || item.number),
  ]
    .filter(Boolean)
    .join(' · ');
};

const badge = item => {
  if (item.doc?.kind)
    return {
      icon: docIcon(item.doc.kind),
      tone: docTone(item.doc.kind),
      label: docLabel(t, item.doc.kind, item.doc.numero),
    };
  if (item.source === 'task')
    return {
      icon: 'i-lucide-list-checks',
      tone: TONES.slate,
      label: t('OUTSIDER_AGENDA.BADGE.TASK', {
        code: item.opportunity?.code || '',
      }),
    };
  if (item.source === 'call')
    return {
      icon: 'i-lucide-phone-missed',
      tone: TONES.ruby,
      label: t('OUTSIDER_AGENDA.BADGE.MISSED'),
    };
  if (item.source === 'log')
    return {
      icon: 'i-lucide-notebook-pen',
      tone: TONES.teal,
      label: t(`OUTSIDER_AGENDA.RESULTS.${String(item.result).toUpperCase()}`),
    };
  return {
    icon: 'i-lucide-phone-forwarded',
    tone: TONES.iris,
    label: t('OUTSIDER_AGENDA.BADGE.CALLBACK'),
  };
};

const text = item =>
  item.source === 'task' ? item.title : item.note || item.title || '';

const responsible = item =>
  item.assignee?.name ||
  item.person?.name ||
  (item.source === 'call' ? t('OUTSIDER_AGENDA.YOU') : '—');

const sourceLabel = item =>
  t(`OUTSIDER_AGENDA.SOURCE.${String(item.source).toUpperCase()}`);

const when = item => item.due_at || item.done_at;
const late = item =>
  view.value !== 'done' && item.source !== 'call' && isOverdue(item.due_at);

const phoneOf = item => item.contact?.phone_number || item.number;

const callItem = item =>
  actions.call(phoneOf(item), {
    ...agendaContext(item),
  });

const register = item => openContactLog(agendaContext(item));

const openDeal = async deal => {
  try {
    const { data } = await CrmAPI.getOpportunity(deal.id);
    drawerRef.value?.open(data);
  } catch (error) {
    useAlert(errorMessage(t, error));
  }
};

// --- Reativar
const scheduleClient = item =>
  openSchedule({
    contact: item.contact || null,
    client: {
      empresa: item.empresa,
      codigo: item.cliente_codigo,
      nome: item.cliente,
    },
    erp: {
      empresa: item.empresa,
      cliente_codigo: item.cliente_codigo,
      cliente: item.cliente,
    },
    note: t('OUTSIDER_AGENDA.REACTIVATE.SUBJECT'),
  });

const callClient = item =>
  actions.call(item.contact.phone_number, {
    contact: item.contact,
    client: {
      empresa: item.empresa,
      codigo: item.cliente_codigo,
      nome: item.cliente,
    },
    erp: {
      empresa: item.empresa,
      cliente_codigo: item.cliente_codigo,
      cliente: item.cliente,
    },
  });

const chip = active =>
  active
    ? 'bg-n-slate-12 text-n-slate-1 outline-n-slate-12'
    : 'bg-n-solid-1 text-n-slate-12 outline-n-weak hover:bg-n-alpha-2';
</script>

<template>
  <div class="flex flex-col gap-4">
    <div class="flex flex-wrap items-center gap-2">
      <button
        v-for="key in VIEWS"
        :key="key"
        type="button"
        class="inline-flex items-center gap-2 px-3 py-1.5 text-sm rounded-full outline outline-1 -outline-offset-1"
        :class="chip(view === key)"
        :aria-pressed="view === key"
        @click="view = key"
      >
        {{ t(`OUTSIDER_AGENDA.VIEWS.${key.toUpperCase()}`) }}
        <span
          v-if="viewCount(key) !== null"
          class="text-xs"
          :class="
            key === 'overdue' && viewCount(key)
              ? 'font-medium text-n-ruby-11'
              : 'opacity-70'
          "
        >
          {{ viewCount(key) }}
        </span>
      </button>
      <div class="flex-1" />
      <Button
        sm
        teal
        icon="i-lucide-plus"
        :label="t('OUTSIDER_AGENDA.SCHEDULE')"
        @click="openSchedule({})"
      />
    </div>

    <div class="flex flex-wrap items-center gap-2">
      <label
        class="flex items-center flex-1 min-w-[14rem] max-w-sm gap-2 px-3 py-2 mb-0 rounded-lg bg-n-solid-1 outline outline-1 -outline-offset-1 outline-n-weak"
      >
        <Icon icon="i-lucide-search" class="size-4 text-n-slate-10" />
        <input
          v-model="search"
          type="search"
          class="flex-1 min-w-0 p-0 mb-0 text-sm bg-transparent border-0 outline-none reset-base"
          :placeholder="t('OUTSIDER_AGENDA.FILTERS.SEARCH')"
        />
      </label>
      <select
        v-model="assignee"
        class="pl-3 pr-8 py-2 mb-0 text-sm rounded-lg w-auto bg-n-solid-1 outline outline-1 -outline-offset-1 outline-n-weak"
        :aria-label="t('OUTSIDER_AGENDA.FILTERS.WHO')"
      >
        <option
          v-for="option in assigneeOptions"
          :key="option.value"
          :value="option.value"
        >
          {{ option.label }}
        </option>
      </select>
      <select
        v-if="view !== 'reactivate'"
        v-model="source"
        class="pl-3 pr-8 py-2 mb-0 text-sm rounded-lg w-auto bg-n-solid-1 outline outline-1 -outline-offset-1 outline-n-weak"
        :aria-label="t('OUTSIDER_AGENDA.FILTERS.SOURCE')"
      >
        <option v-for="key in SOURCES" :key="key" :value="key">
          {{
            t(`OUTSIDER_AGENDA.FILTERS.SOURCES.${(key || 'all').toUpperCase()}`)
          }}
        </option>
      </select>
    </div>

    <div
      class="flex flex-wrap items-center justify-between gap-2 text-xs text-n-slate-11"
    >
      <span>{{ summary }}</span>
      <span class="flex items-center gap-2">
        <span
          v-if="view !== 'reactivate' && erp.enabled && erp.error"
          class="inline-flex items-center gap-1 text-n-amber-11"
        >
          <Icon icon="i-lucide-triangle-alert" class="size-3.5" />
          {{ t('OUTSIDER_AGENDA.ERP_DOWN') }}
        </span>
        <span
          v-else-if="view !== 'reactivate' && erp.enabled && erp.no_code"
          class="inline-flex items-center gap-1 text-n-amber-11"
        >
          <Icon icon="i-lucide-info" class="size-3.5" />
          {{ t('OUTSIDER_AGENDA.NO_ERP_CODE') }}
        </span>
        {{ updatedText }}
      </span>
    </div>

    <div v-if="loading && !rows.length" class="flex justify-center p-8">
      <Spinner class="text-n-slate-10" />
    </div>

    <!-- Reativar: clientes que pararam de comprar -->
    <template v-else-if="view === 'reactivate'">
      <div
        v-if="reactivation?.no_code"
        class="flex flex-col items-center gap-3 p-10 text-center rounded-xl bg-n-alpha-1"
      >
        <Icon icon="i-lucide-user-x" class="size-10 text-n-slate-9" />
        <p class="max-w-md mb-0 text-sm text-n-slate-11">
          {{ t('OUTSIDER_AGENDA.REACTIVATE.NO_CODE') }}
        </p>
      </div>
      <div
        v-else-if="!rows.length"
        class="flex flex-col items-center gap-3 p-10 text-center rounded-xl bg-n-alpha-1"
      >
        <Icon icon="i-lucide-repeat" class="size-10 text-n-slate-9" />
        <p class="max-w-md mb-0 text-sm text-n-slate-11">
          {{ t('OUTSIDER_AGENDA.REACTIVATE.EMPTY') }}
        </p>
      </div>
      <div
        v-else
        class="overflow-hidden rounded-xl bg-n-solid-2 outline outline-1 -outline-offset-1 outline-n-container"
      >
        <div
          class="hidden md:grid grid-cols-[1fr_8rem_8rem_auto] gap-3 px-4 py-3 text-xs font-medium tracking-wide uppercase border-b text-n-slate-11 border-n-weak"
        >
          <span>{{ t('OUTSIDER_AGENDA.REACTIVATE.CLIENT') }}</span>
          <span>{{ t('OUTSIDER_AGENDA.REACTIVATE.LAST') }}</span>
          <span>{{ t('OUTSIDER_AGENDA.REACTIVATE.TOTAL') }}</span>
          <span />
        </div>
        <ul class="flex flex-col mb-0 list-none divide-y divide-n-weak">
          <li
            v-for="item in rows"
            :key="`${item.empresa}:${item.cliente_codigo}`"
            class="grid items-center gap-3 px-4 py-3 md:grid-cols-[1fr_8rem_8rem_auto]"
          >
            <div class="flex flex-col min-w-0 gap-0.5">
              <span class="text-sm truncate text-n-slate-12">
                {{ item.cliente }}
                <span class="text-xs text-n-slate-10">
                  · {{ companyName(item.empresa) }}
                  <template v-if="item.cidade">· {{ item.cidade }}</template>
                </span>
              </span>
              <span class="text-xs truncate text-n-slate-11">
                <template v-if="item.contact">
                  {{ item.contact.name }} ·
                  {{ formatPhone(item.contact.phone_number) }}
                </template>
                <template v-else>{{
                  t('OUTSIDER_AGENDA.REACTIVATE.NO_CONTACT')
                }}</template>
              </span>
            </div>
            <span class="text-sm text-n-slate-12">
              {{ dayLabel(t, item.ultima) }}
              <span class="block text-xs text-n-ruby-11">
                {{ t('OUTSIDER_AGENDA.REACTIVATE.DAYS', { days: item.dias }) }}
              </span>
            </span>
            <span class="text-sm text-n-slate-12">
              {{ formatMoneyShort(Math.round(item.total * 100)) }}
              <span class="block text-xs text-n-slate-10">
                {{
                  t('OUTSIDER_AGENDA.REACTIVATE.ORDERS', {
                    count: item.pedidos,
                  })
                }}
              </span>
            </span>
            <div class="flex items-center justify-end gap-1.5">
              <Button
                v-if="item.contact?.phone_number"
                xs
                faded
                teal
                icon="i-lucide-phone-outgoing"
                :label="t('OUTSIDER_AGENDA.ACTIONS.CALL')"
                @click="callClient(item)"
              />
              <Button
                xs
                faded
                slate
                icon="i-lucide-calendar-plus"
                :title="t('OUTSIDER_AGENDA.SCHEDULE')"
                @click="scheduleClient(item)"
              />
              <router-link
                v-slot="{ navigate }"
                :to="actions.companyRoute(item.empresa, item.cliente_codigo)"
                custom
              >
                <Button
                  xs
                  faded
                  slate
                  icon="i-lucide-building-2"
                  :title="t('OUTSIDER_AGENDA.ACTIONS.COMPANY')"
                  @click="navigate"
                />
              </router-link>
            </div>
          </li>
        </ul>
      </div>
    </template>

    <div
      v-else-if="!rows.length"
      class="flex flex-col items-center gap-3 p-10 text-center rounded-xl bg-n-alpha-1"
    >
      <Icon icon="i-lucide-calendar-check" class="size-10 text-n-slate-9" />
      <p class="max-w-md mb-0 text-sm text-n-slate-11">
        {{ t(`OUTSIDER_AGENDA.EMPTY.${view.toUpperCase()}`) }}
      </p>
    </div>

    <div
      v-else
      class="overflow-hidden rounded-xl bg-n-solid-2 outline outline-1 -outline-offset-1 outline-n-container"
    >
      <div
        class="hidden md:grid grid-cols-[6.5rem_1fr_9rem_6.5rem] gap-3 px-4 py-3 text-xs font-medium tracking-wide uppercase border-b text-n-slate-11 border-n-weak"
      >
        <span>
          {{
            view === 'done'
              ? t('OUTSIDER_AGENDA.COLUMNS.DONE')
              : t('OUTSIDER_AGENDA.COLUMNS.WHEN')
          }}
        </span>
        <span>{{ t('OUTSIDER_AGENDA.COLUMNS.CLIENT') }}</span>
        <span>{{ t('OUTSIDER_AGENDA.COLUMNS.RESPONSIBLE') }}</span>
        <span />
      </div>
      <ul class="flex flex-col mb-0 list-none divide-y divide-n-weak">
        <li
          v-for="item in rows"
          :key="item.key"
          class="grid items-center gap-3 px-4 py-3 cursor-pointer md:grid-cols-[6.5rem_1fr_9rem_6.5rem] hover:bg-n-alpha-1"
          :class="
            selected?.key === item.key
              ? 'bg-n-teal-2 shadow-[inset_3px_0_0_var(--color-teal-9,#0f6b3e)]'
              : ''
          "
          @click="selected = item"
        >
          <span
            class="flex flex-col text-sm"
            :class="late(item) ? 'text-n-ruby-11' : 'text-n-slate-12'"
          >
            <span>{{ when(item) ? dayLabel(t, when(item)) : '—' }}</span>
            <span class="text-xs" :class="late(item) ? '' : 'text-n-slate-11'">
              {{ timeLabel(when(item)) }}
              <template v-if="late(item)">
                · {{ t('OUTSIDER_AGENDA.LATE') }}
              </template>
            </span>
          </span>
          <div class="flex flex-col min-w-0 gap-1">
            <span class="text-sm truncate text-n-slate-12">
              {{ who(item) }}
              <span v-if="place(item)" class="text-xs text-n-slate-10">
                · {{ place(item) }}
              </span>
            </span>
            <span class="flex items-center min-w-0 gap-2 text-sm">
              <span
                class="inline-flex items-center gap-1 px-1.5 py-0.5 text-xs rounded shrink-0"
                :class="badge(item).tone"
              >
                <Icon :icon="badge(item).icon" class="size-3" />
                {{ badge(item).label }}
              </span>
              <span class="truncate text-n-slate-11">{{ text(item) }}</span>
            </span>
          </div>
          <span class="flex flex-col min-w-0 text-sm">
            <span class="truncate text-n-slate-12">{{
              responsible(item)
            }}</span>
            <span class="text-xs text-n-slate-10">{{ sourceLabel(item) }}</span>
          </span>
          <div class="flex justify-end">
            <Button
              v-if="view !== 'done' && phoneOf(item)"
              xs
              faded
              teal
              icon="i-lucide-phone-outgoing"
              :label="t('OUTSIDER_AGENDA.ACTIONS.CALL')"
              @click.stop="callItem(item)"
            />
            <Button
              v-else-if="view !== 'done'"
              xs
              faded
              slate
              icon="i-lucide-notebook-pen"
              :label="t('OUTSIDER_AGENDA.ACTIONS.REGISTER')"
              @click.stop="register(item)"
            />
          </div>
        </li>
      </ul>
    </div>

    <AgendaDetail
      :item="selected"
      :write-companies="erp.write_companies || []"
      @close="selected = null"
      @open-deal="openDeal"
    />
    <OpportunityDrawer
      ref="drawerRef"
      :access="access"
      :pipelines="pipelines"
      @edit="opportunity => dialogRef?.open(opportunity)"
      @changed="load({ silent: true })"
    />
    <OpportunityDialog
      ref="dialogRef"
      :access="access"
      :pipelines="pipelines"
      :agents="agents"
      @saved="load({ silent: true })"
    />
  </div>
</template>
