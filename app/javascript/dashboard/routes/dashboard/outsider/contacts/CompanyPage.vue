<script setup>
// OUTSIDER (Contatos > Empresas): a página de uma empresa, que é um cliente do ERP (unidade + código). No topo, o
// cadastro e os números (último contato, última compra, quanto comprou em 12 meses, o que está em andamento, máquinas);
// "Voltar para <pessoa>" quando se veio da página de uma pessoa. Embaixo, o mesmo caminho da pessoa (1 Próxima ação,
// 2 Em andamento, 3 Últimos contatos) e, ao lado, "Para consulta": as pessoas desta empresa, o que ela compra e as
// máquinas. Abas com as listas completas. Só leitura do ERP; cada parte que falhar fica vazia com o aviso.
import { ref, computed, watch, onMounted } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute } from 'vue-router';
import AgendaAPI from 'dashboard/api/outsider/agenda';
import Button from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import CopyField from './parts/CopyField.vue';
import StepTitle from './parts/StepTitle.vue';
import NextActions from './parts/NextActions.vue';
import InProgressList from './parts/InProgressList.vue';
import RecentList from './parts/RecentList.vue';
import FollowupList from '../agenda/FollowupList.vue';
import { initials } from './parts/initials';
import { formatPhone } from '../voice/format';
import { formatDate, formatMoney } from '../erp/erpStore';
import { statusClass } from '../erp/records/recordsConfig';
import { machineName, machineTag } from '../erp/rentals/rentalHelpers';
import {
  contactLog,
  dayLabel,
  followupContext,
  openContactLog,
  openSchedule,
  timeLabel,
} from '../agenda/contactLog';
import {
  askWhatsappNotice,
  COMPANIES_ROUTE,
  useContactActions,
} from '../agenda/contactActions';

const { t } = useI18n();
const route = useRoute();
const actions = useContactActions();

const TABS = ['summary', 'people', 'docs', 'rentals', 'ranking', 'followups'];
const tab = ref('summary');
const loading = ref(true);
const failure = ref('');
const data = ref(null);
let sequence = 0;

const company = computed(() => String(route.params.company || ''));
const code = computed(() => Number(route.params.code));
const from = computed(() =>
  route.query.from
    ? { id: Number(route.query.from), name: route.query.from_name || '' }
    : null
);

const list = value => (Array.isArray(value) ? value : []);
const errorOf = value => (Array.isArray(value) ? '' : value?.error || '');

const client = computed(() => data.value?.cliente || {});
const name = computed(() => client.value.fantasia || client.value.nome || '');
const people = computed(() => list(data.value?.pessoas));
const purchases = computed(() => data.value?.compras || null);
const ranking = computed(() => list(data.value?.ranking));
const deals = computed(() => list(data.value?.deals));
const nextItems = computed(() => list(data.value?.next_action));
const access = computed(() => data.value?.access || {});
const followups = computed(() => data.value?.followups || {});
const contracts = computed(() => list(data.value?.locacao?.contracts));
const erpDown = computed(() => (data.value?.erros || []).length > 0);

// orçamentos em negociação, OS abertas e contratos de locação ativos
const docs = computed(() => [
  ...list(data.value?.abertos),
  ...contracts.value
    .filter(row => row.status === 'ATIVO')
    .map(row => ({
      kind: 'contracts',
      banco: row.banco,
      numero: row.numero,
      data: row.inicio,
      status: row.status,
      total: Number(row.parcela) || Number(row.total) || 0,
      tipo: row.tipo,
    })),
]);

const rented = computed(() =>
  contracts.value.flatMap(row =>
    (row.maquinas || []).map(item => ({ ...item, contrato: row.numero }))
  )
);
const machines = computed(() => [
  ...rented.value.map(item => ({ ...item, rented: true })),
  ...list(data.value?.locacao?.machines),
]);

// últimos contatos: os do chat e da Agenda (pessoas desta empresa) com os follow-ups do ERP
const recent = computed(() => {
  const erp = list(followups.value.recentes).map(row => ({
    type: 'followup',
    at: row.concluido || row.inclusao,
    kind: row.kind,
    numero: row.codigo_origem,
    origem: row.origem,
    note: row.observacao,
    user_name: row.vendedor,
  }));
  return [...list(data.value?.recent), ...erp]
    .filter(event => event.at)
    .sort((a, b) => new Date(b.at) - new Date(a.at));
});

const mainPerson = computed(
  () =>
    people.value.find(person => person.conversation_id && person.phone) ||
    people.value.find(person => person.phone) ||
    people.value[0] ||
    null
);
const contactOf = person =>
  person
    ? { id: person.id, name: person.name, phone_number: person.phone }
    : null;
const mainContact = computed(() => contactOf(mainPerson.value));
const phoneNumber = computed(
  () => mainPerson.value?.phone || client.value.celular || client.value.fone
);

const header = computed(() =>
  [
    t('OUTSIDER_AGENDA.COMPANY.ERP_CODE', { code: code.value }),
    client.value.documento,
    [client.value.cidade, client.value.uf].filter(Boolean).join('/'),
    data.value?.empresa_nome,
  ]
    .filter(Boolean)
    .join(' · ')
);

const daysAgo = value => {
  if (!value) return null;
  const date = new Date(`${String(value).slice(0, 10)}T12:00:00`);
  return Math.max(0, Math.round((Date.now() - date.getTime()) / 86400000));
};

const stats = computed(() => {
  const last = recent.value[0];
  const openTotal =
    docs.value.reduce((sum, doc) => sum + Number(doc.total || 0), 0) +
    deals.value.reduce((sum, deal) => sum + (deal.value_cents || 0) / 100, 0);
  return [
    {
      key: 'last_contact',
      value: last
        ? `${dayLabel(t, last.at)} ${timeLabel(last.at)}`.trim()
        : '—',
      hint: last
        ? t(`OUTSIDER_AGENDA.RECENT.KINDS.${last.type.toUpperCase()}`)
        : '',
    },
    {
      key: 'last_purchase',
      value: purchases.value?.ultima ? formatDate(purchases.value.ultima) : '—',
      hint: purchases.value?.ultima
        ? t('OUTSIDER_AGENDA.COMPANY.DAYS_AGO', {
            days: daysAgo(purchases.value.ultima),
          })
        : '',
    },
    {
      key: 'bought_12m',
      value: purchases.value ? formatMoney(purchases.value.total_12m) : '—',
      hint: purchases.value
        ? t('OUTSIDER_AGENDA.COMPANY.ORDERS', {
            count: purchases.value.pedidos_12m,
          })
        : '',
    },
    {
      key: 'in_progress',
      value: t('OUTSIDER_AGENDA.COMPANY.IN_PROGRESS_VALUE', {
        deals: deals.value.length,
        docs: docs.value.length,
      }),
      hint: openTotal
        ? t('OUTSIDER_AGENDA.COMPANY.OPEN_TOTAL', {
            value: formatMoney(openTotal),
          })
        : '',
    },
    {
      key: 'machines',
      value: String(machines.value.length),
      hint: rented.value.length
        ? t('OUTSIDER_AGENDA.COMPANY.RENTED', { count: rented.value.length })
        : '',
    },
  ];
});

const load = async ({ silent = false } = {}) => {
  sequence += 1;
  const mine = sequence;
  if (!silent) loading.value = true;
  try {
    const response = await AgendaAPI.company(company.value, code.value);
    if (mine !== sequence) return;
    data.value = response.data;
    failure.value = '';
  } catch (error) {
    if (mine === sequence)
      failure.value = error?.response?.status === 404 ? 'NOT_FOUND' : 'FAILED';
  } finally {
    if (mine === sequence) loading.value = false;
  }
};

watch([company, code], () => {
  tab.value = 'summary';
  data.value = null;
  load();
});

watch(
  () => contactLog.version,
  () => load({ silent: true })
);

onMounted(load);

const erpRef = computed(() => ({
  empresa: company.value,
  cliente_codigo: code.value,
  cliente: name.value,
}));
const clientRef = computed(() => ({
  empresa: company.value,
  codigo: code.value,
  nome: name.value,
}));

const callCompany = () =>
  actions.call(phoneNumber.value, {
    contact: mainContact.value,
    client: clientRef.value,
    erp: erpRef.value,
    deals: deals.value,
  });

const callPerson = person =>
  actions.call(person.phone, {
    contact: contactOf(person),
    client: clientRef.value,
    erp: erpRef.value,
  });

const schedule = () =>
  openSchedule({
    contact: mainContact.value,
    client: clientRef.value,
    erp: erpRef.value,
    deals: deals.value,
  });

const registerFollowup = row =>
  openContactLog(
    followupContext(row, data.value?.followup_write_companies || [], {
      contact: mainContact.value,
    })
  );

const address = computed(() =>
  [
    [client.value.endereco, client.value.numero].filter(Boolean).join(', '),
    client.value.complemento,
    client.value.bairro,
    [client.value.cidade, client.value.uf].filter(Boolean).join('/'),
    client.value.cep,
  ]
    .filter(Boolean)
    .join(' · ')
);

const period = row =>
  `${formatDate(row.inicio) || '—'} → ${formatDate(row.termino) || '—'}`;

const rankingUnit = item =>
  item.quantidade
    ? `${Number(item.quantidade).toLocaleString('pt-BR')} ${t('OUTSIDER_AGENDA.COMPANY.UNITS')}`
    : '';
</script>

<template>
  <section class="flex w-full h-full overflow-hidden bg-n-surface-1">
    <main class="flex-1 px-6 overflow-y-auto">
      <div class="w-full max-w-6xl pt-6 pb-10 mx-auto">
        <nav class="flex flex-wrap items-center gap-3 mb-3">
          <router-link
            v-if="from"
            v-slot="{ navigate }"
            :to="actions.personRoute(from.id)"
            custom
          >
            <Button
              sm
              slate
              outline
              icon="i-lucide-chevron-left"
              :label="
                t('OUTSIDER_AGENDA.COMPANY.BACK_TO', {
                  name: from.name || t('OUTSIDER_AGENDA.PERSON.KIND'),
                })
              "
              @click="navigate"
            />
          </router-link>
          <span class="flex items-center gap-1 text-xs text-n-slate-11">
            <span>{{ t('OUTSIDER_AGENDA.PEOPLE.SECTION') }}</span>
            <span>·</span>
            <router-link
              :to="{
                name: COMPANIES_ROUTE,
                params: { accountId: route.params.accountId },
              }"
              class="hover:underline"
            >
              {{ t('OUTSIDER_AGENDA.COMPANIES.TITLE') }}
            </router-link>
            <template v-if="name">
              <span>·</span>
              <span class="truncate text-n-slate-12">{{ name }}</span>
            </template>
          </span>
        </nav>

        <div v-if="loading && !data" class="flex justify-center p-10">
          <Spinner class="text-n-slate-10" />
        </div>
        <div
          v-else-if="!data"
          class="flex flex-col items-center gap-3 p-10 text-center rounded-xl bg-n-alpha-1"
        >
          <Icon icon="i-lucide-building" class="size-10 text-n-slate-9" />
          <p class="max-w-md mb-0 text-sm text-n-slate-11">
            {{ t(`OUTSIDER_AGENDA.COMPANY.${failure || 'FAILED'}`) }}
          </p>
        </div>

        <template v-else>
          <div
            class="flex flex-col gap-4 p-5 mb-5 rounded-xl bg-n-solid-2 outline outline-1 -outline-offset-1 outline-n-container"
          >
            <div class="flex flex-wrap items-center gap-4">
              <span
                class="inline-flex items-center justify-center text-lg font-medium rounded-xl size-14 shrink-0 bg-n-teal-3 text-n-teal-11"
              >
                {{ initials(name) }}
              </span>
              <div class="flex flex-col flex-1 min-w-[12rem] gap-0.5">
                <h1 class="mb-0 text-xl font-medium text-n-slate-12">
                  {{ name }}
                </h1>
                <span class="text-sm text-n-slate-11">{{ header }}</span>
                <span
                  v-if="client.fantasia && client.nome !== client.fantasia"
                  class="text-xs text-n-slate-10"
                >
                  {{ client.nome }}
                </span>
              </div>
              <div class="flex flex-wrap items-center gap-2">
                <Button
                  v-if="phoneNumber && access.voice"
                  teal
                  icon="i-lucide-phone-outgoing"
                  :label="t('OUTSIDER_AGENDA.ACTIONS.CALL')"
                  @click="callCompany"
                />
                <Button
                  v-if="mainContact?.phone_number"
                  slate
                  faded
                  icon="i-lucide-bell-ring"
                  :label="t('OUTSIDER_AGENDA.ACTIONS.NOTICE')"
                  :title="t('OUTSIDER_AGENDA.NOTICE.HINT')"
                  @click="askWhatsappNotice(mainContact)"
                />
                <Button
                  v-if="mainContact"
                  slate
                  faded
                  icon="i-lucide-message-circle"
                  :label="t('OUTSIDER_AGENDA.ACTIONS.OPEN_CONVERSATION')"
                  @click="actions.openConversation(mainContact)"
                />
                <Button
                  v-if="access.crm"
                  slate
                  faded
                  icon="i-lucide-calendar-plus"
                  :label="t('OUTSIDER_AGENDA.SCHEDULE')"
                  @click="schedule"
                />
              </div>
            </div>
            <div
              class="grid gap-3 pt-3 border-t sm:grid-cols-3 lg:grid-cols-5 border-n-weak"
            >
              <div
                v-for="stat in stats"
                :key="stat.key"
                class="flex flex-col min-w-0 gap-0.5"
              >
                <span class="text-xs text-n-slate-11">
                  {{
                    t(`OUTSIDER_AGENDA.COMPANY.STATS.${stat.key.toUpperCase()}`)
                  }}
                </span>
                <span class="text-base font-medium truncate text-n-slate-12">
                  {{ stat.value }}
                </span>
                <span class="text-xs truncate text-n-slate-10">
                  {{ stat.hint }}
                </span>
              </div>
            </div>
            <div
              v-if="erpDown"
              class="flex items-center gap-2 text-xs text-n-amber-11"
            >
              <Icon icon="i-lucide-triangle-alert" class="size-3.5" />
              {{ t('OUTSIDER_AGENDA.COMPANY.PARTIAL') }}
            </div>
          </div>

          <div
            class="flex items-center gap-1 mb-4 overflow-x-auto border-b border-n-weak"
            role="tablist"
          >
            <button
              v-for="key in TABS"
              :key="key"
              type="button"
              role="tab"
              class="px-3 py-2 -mb-px text-sm border-b-2 whitespace-nowrap"
              :class="
                tab === key
                  ? 'border-n-slate-12 text-n-slate-12 font-medium'
                  : 'border-transparent text-n-slate-11 hover:text-n-slate-12'
              "
              :aria-selected="tab === key"
              @click="tab = key"
            >
              {{ t(`OUTSIDER_AGENDA.COMPANY.TABS.${key.toUpperCase()}`) }}
            </button>
          </div>

          <!-- Resumo -->
          <div
            v-if="tab === 'summary'"
            class="grid gap-5 lg:grid-cols-[minmax(0,1fr)_21rem]"
          >
            <div class="flex flex-col gap-5 min-w-0">
              <section>
                <StepTitle
                  :number="1"
                  :title="t('OUTSIDER_AGENDA.NEXT.TITLE')"
                  :hint="t('OUTSIDER_AGENDA.NEXT.HINT_COMPANY')"
                />
                <NextActions
                  :items="nextItems"
                  :error="errorOf(data.next_action)"
                  :fallback-contact="mainContact"
                />
              </section>
              <section>
                <StepTitle
                  :number="2"
                  :title="t('OUTSIDER_AGENDA.PROGRESS.TITLE')"
                  :hint="t('OUTSIDER_AGENDA.PROGRESS.HINT_COMPANY')"
                />
                <InProgressList :deals="deals" :docs="docs" />
              </section>
              <section>
                <StepTitle
                  :number="3"
                  :title="t('OUTSIDER_AGENDA.RECENT.TITLE')"
                  :hint="t('OUTSIDER_AGENDA.RECENT.HINT_COMPANY')"
                />
                <RecentList :events="recent" :limit="8" show-person />
              </section>
            </div>

            <aside class="flex flex-col gap-3">
              <span
                class="text-xs font-medium tracking-wide uppercase text-n-slate-11"
              >
                {{ t('OUTSIDER_AGENDA.COMPANY.FOR_REFERENCE') }}
              </span>
              <div
                class="flex flex-col gap-1 p-3 rounded-xl bg-n-solid-2 outline outline-1 -outline-offset-1 outline-n-container"
              >
                <span
                  class="mb-1 text-xs font-medium tracking-wide uppercase text-n-slate-10"
                >
                  {{ t('OUTSIDER_AGENDA.COMPANY.PEOPLE_HERE') }}
                </span>
                <span v-if="!people.length" class="text-xs text-n-slate-11">
                  {{ t('OUTSIDER_AGENDA.COMPANY.NO_PEOPLE') }}
                </span>
                <div
                  v-for="person in people.slice(0, 5)"
                  :key="person.id"
                  class="flex items-center gap-2 py-1"
                >
                  <router-link
                    :to="actions.personRoute(person.id)"
                    class="flex flex-col flex-1 min-w-0 hover:underline"
                  >
                    <span class="text-sm truncate text-n-slate-12">
                      {{ person.name }}
                    </span>
                    <span class="text-xs truncate text-n-slate-11">
                      {{ formatPhone(person.phone) || person.email }}
                    </span>
                  </router-link>
                  <Button
                    v-if="person.phone && access.voice"
                    xs
                    teal
                    faded
                    icon="i-lucide-phone-outgoing"
                    :title="t('OUTSIDER_AGENDA.ACTIONS.CALL')"
                    @click="callPerson(person)"
                  />
                  <Button
                    xs
                    slate
                    faded
                    icon="i-lucide-message-circle"
                    :title="t('OUTSIDER_AGENDA.ACTIONS.OPEN_CONVERSATION')"
                    @click="actions.openConversation(contactOf(person))"
                  />
                </div>
              </div>

              <div
                class="flex flex-col gap-1 p-3 rounded-xl bg-n-solid-2 outline outline-1 -outline-offset-1 outline-n-container"
              >
                <span class="flex items-center justify-between mb-1">
                  <span
                    class="text-xs font-medium tracking-wide uppercase text-n-slate-10"
                  >
                    {{ t('OUTSIDER_AGENDA.COMPANY.BUYS') }}
                  </span>
                  <button
                    v-if="ranking.length"
                    type="button"
                    class="text-xs text-n-blue-11 hover:underline"
                    @click="tab = 'ranking'"
                  >
                    {{ t('OUTSIDER_AGENDA.COMPANY.TABS.RANKING') }}
                  </button>
                </span>
                <span v-if="!ranking.length" class="text-xs text-n-slate-11">
                  {{ t('OUTSIDER_AGENDA.COMPANY.NO_RANKING') }}
                </span>
                <div
                  v-for="item in ranking.slice(0, 4)"
                  :key="item.codigo"
                  class="flex items-center justify-between gap-2 py-0.5 text-sm"
                >
                  <span class="truncate text-n-slate-12">
                    {{ item.descricao || `#${item.codigo}` }}
                  </span>
                  <span class="text-xs shrink-0 text-n-slate-11">
                    {{ formatMoney(item.total) }}
                  </span>
                </div>
              </div>

              <div
                v-if="machines.length"
                class="flex flex-col gap-1 p-3 rounded-xl bg-n-solid-2 outline outline-1 -outline-offset-1 outline-n-container"
              >
                <span class="flex items-center justify-between mb-1">
                  <span
                    class="text-xs font-medium tracking-wide uppercase text-n-slate-10"
                  >
                    {{ t('OUTSIDER_AGENDA.COMPANY.MACHINES') }}
                  </span>
                  <button
                    type="button"
                    class="text-xs text-n-blue-11 hover:underline"
                    @click="tab = 'rentals'"
                  >
                    {{ t('OUTSIDER_AGENDA.COMPANY.TABS.RENTALS') }}
                  </button>
                </span>
                <div
                  v-for="machine in machines.slice(0, 4)"
                  :key="`${machine.base || machine.banco}:${machine.maquina || machine.numero}`"
                  class="flex items-center gap-2 py-0.5 text-sm"
                >
                  <span class="truncate text-n-slate-12">
                    {{ machineName(machine) }} · {{ machineTag(machine) }}
                  </span>
                  <span
                    v-if="machine.rented || machine.situacao"
                    class="px-1.5 py-0.5 text-[11px] rounded-md shrink-0"
                    :class="
                      statusClass(
                        machine.situacao === 'EM OS' ? 'EM OS' : 'ATIVO'
                      )
                    "
                  >
                    {{
                      machine.situacao === 'EM OS'
                        ? machine.situacao
                        : machine.rented
                          ? t('OUTSIDER_AGENDA.COMPANY.RENTED_TAG')
                          : machine.situacao
                    }}
                  </span>
                </div>
              </div>
            </aside>
          </div>

          <!-- Pessoas -->
          <div v-else-if="tab === 'people'" class="flex flex-col gap-4">
            <div
              class="grid gap-x-6 gap-y-1 p-4 rounded-xl sm:grid-cols-2 lg:grid-cols-3 bg-n-solid-2 outline outline-1 -outline-offset-1 outline-n-container"
            >
              <CopyField
                :label="t('OUTSIDER_AGENDA.COMPANY.DOCUMENT')"
                :value="client.documento"
              />
              <CopyField
                :label="t('OUTSIDER_AGENDA.PERSON.PHONE')"
                :value="formatPhone(client.celular || client.fone)"
              />
              <CopyField
                :label="t('OUTSIDER_AGENDA.PERSON.EMAIL')"
                :value="client.email"
              />
              <CopyField
                class="sm:col-span-2 lg:col-span-3"
                :label="t('OUTSIDER_AGENDA.COMPANY.ADDRESS')"
                :value="address"
              />
            </div>
            <div
              v-if="!people.length"
              class="px-4 py-3 text-sm rounded-xl text-n-slate-11 bg-n-alpha-1"
            >
              {{ t('OUTSIDER_AGENDA.COMPANY.NO_PEOPLE') }}
            </div>
            <ul
              v-else
              class="flex flex-col mb-0 overflow-hidden list-none divide-y rounded-xl bg-n-solid-2 outline outline-1 -outline-offset-1 outline-n-container divide-n-weak"
            >
              <li
                v-for="person in people"
                :key="person.id"
                class="flex items-center gap-3 px-4 py-2.5"
              >
                <router-link
                  :to="actions.personRoute(person.id)"
                  class="flex flex-col flex-1 min-w-0 hover:underline"
                >
                  <span class="text-sm truncate text-n-slate-12">
                    {{ person.name }}
                  </span>
                  <span class="text-xs truncate text-n-slate-11">
                    {{
                      [formatPhone(person.phone), person.email]
                        .filter(Boolean)
                        .join(' · ')
                    }}
                  </span>
                </router-link>
                <Button
                  v-if="person.phone && access.voice"
                  xs
                  teal
                  faded
                  icon="i-lucide-phone-outgoing"
                  :label="t('OUTSIDER_AGENDA.ACTIONS.CALL')"
                  @click="callPerson(person)"
                />
                <Button
                  xs
                  slate
                  faded
                  icon="i-lucide-message-circle"
                  :label="t('OUTSIDER_AGENDA.ACTIONS.OPEN_CONVERSATION')"
                  @click="actions.openConversation(contactOf(person))"
                />
              </li>
            </ul>
          </div>

          <!-- Documentos do ERP em andamento -->
          <InProgressList
            v-else-if="tab === 'docs'"
            :docs="docs"
            :empty-text="t('OUTSIDER_AGENDA.COMPANY.NO_DOCS')"
          />

          <!-- Locação: contratos e máquinas -->
          <div v-else-if="tab === 'rentals'" class="flex flex-col gap-4">
            <div
              v-if="!contracts.length && !machines.length"
              class="px-4 py-3 text-sm rounded-xl text-n-slate-11 bg-n-alpha-1"
            >
              {{ t('OUTSIDER_AGENDA.COMPANY.NO_RENTALS') }}
            </div>
            <ul
              v-if="contracts.length"
              class="flex flex-col mb-0 overflow-hidden list-none divide-y rounded-xl bg-n-solid-2 outline outline-1 -outline-offset-1 outline-n-container divide-n-weak"
            >
              <li v-for="row in contracts" :key="`${row.banco}:${row.numero}`">
                <router-link
                  :to="actions.docRoute('contracts', row.banco, row.numero)"
                  class="flex items-center gap-3 px-4 py-2.5 hover:bg-n-alpha-1"
                >
                  <Icon
                    icon="i-lucide-file-signature"
                    class="size-4 shrink-0 text-n-iris-11"
                  />
                  <span class="flex flex-col flex-1 min-w-0">
                    <span class="text-sm text-n-slate-12">
                      {{
                        t('OUTSIDER_AGENDA.DOC.CONTRACTS', {
                          number: row.numero,
                        })
                      }}
                      · {{ row.tipo }}
                    </span>
                    <span class="text-xs text-n-slate-11">
                      {{ period(row) }} ·
                      {{
                        t('OUTSIDER_AGENDA.COMPANY.MACHINES_COUNT', {
                          count: (row.maquinas || []).length,
                        })
                      }}
                    </span>
                  </span>
                  <span
                    class="px-2 py-0.5 text-xs rounded-full shrink-0"
                    :class="statusClass(row.status)"
                  >
                    {{ row.status }}
                  </span>
                  <span class="text-sm font-medium shrink-0 text-n-slate-12">
                    {{
                      formatMoney(Number(row.parcela) || Number(row.total) || 0)
                    }}
                  </span>
                </router-link>
              </li>
            </ul>
            <ul
              v-if="machines.length"
              class="flex flex-col mb-0 overflow-hidden list-none divide-y rounded-xl bg-n-solid-2 outline outline-1 -outline-offset-1 outline-n-container divide-n-weak"
            >
              <li
                v-for="machine in machines"
                :key="`${machine.base || machine.banco}:${machine.maquina || machine.numero}:${machine.contrato || ''}`"
              >
                <router-link
                  :to="{
                    name: 'outsider_erp',
                    params: {
                      accountId: route.params.accountId,
                      tab: 'maquinas',
                    },
                    query: {
                      open: `${machine.base || machine.banco}:${machine.maquina || machine.numero}`,
                    },
                  }"
                  class="flex items-center gap-3 px-4 py-2.5 hover:bg-n-alpha-1"
                >
                  <Icon
                    icon="i-lucide-forklift"
                    class="size-4 shrink-0 text-n-slate-10"
                  />
                  <span class="flex-1 min-w-0 text-sm truncate text-n-slate-12">
                    {{ machineName(machine) }} · {{ machineTag(machine) }}
                    <span
                      v-if="machine.contrato"
                      class="text-xs text-n-slate-11"
                    >
                      ·
                      {{
                        t('OUTSIDER_AGENDA.DOC.CONTRACTS', {
                          number: machine.contrato,
                        })
                      }}
                    </span>
                  </span>
                  <span
                    v-if="machine.situacao"
                    class="px-2 py-0.5 text-xs rounded-full shrink-0 bg-n-alpha-2 text-n-slate-11"
                  >
                    {{ machine.situacao }}
                  </span>
                </router-link>
              </li>
            </ul>
          </div>

          <!-- Ranking: o que compra em 12 meses -->
          <div v-else-if="tab === 'ranking'">
            <div
              v-if="!ranking.length"
              class="px-4 py-3 text-sm rounded-xl text-n-slate-11 bg-n-alpha-1"
            >
              {{ t('OUTSIDER_AGENDA.COMPANY.NO_RANKING') }}
            </div>
            <div
              v-else
              class="overflow-hidden rounded-xl bg-n-solid-2 outline outline-1 -outline-offset-1 outline-n-container"
            >
              <div
                class="hidden md:grid grid-cols-[1fr_7rem_8rem_8rem_6rem] gap-3 px-4 py-3 text-xs font-medium tracking-wide uppercase border-b text-n-slate-11 border-n-weak"
              >
                <span>{{ t('OUTSIDER_AGENDA.COMPANY.RANKING.ITEM') }}</span>
                <span>{{ t('OUTSIDER_AGENDA.COMPANY.RANKING.QUANTITY') }}</span>
                <span>{{ t('OUTSIDER_AGENDA.COMPANY.RANKING.TOTAL') }}</span>
                <span>{{ t('OUTSIDER_AGENDA.COMPANY.RANKING.PRICE') }}</span>
                <span>{{ t('OUTSIDER_AGENDA.COMPANY.RANKING.LAST') }}</span>
              </div>
              <ul class="flex flex-col mb-0 list-none divide-y divide-n-weak">
                <li
                  v-for="item in ranking"
                  :key="item.codigo"
                  class="grid items-center gap-3 px-4 py-2.5 text-sm md:grid-cols-[1fr_7rem_8rem_8rem_6rem]"
                >
                  <span class="truncate text-n-slate-12">
                    {{ item.descricao || `#${item.codigo}` }}
                  </span>
                  <span class="text-n-slate-11">{{ rankingUnit(item) }}</span>
                  <span class="font-medium text-n-slate-12">
                    {{ formatMoney(item.total) }}
                  </span>
                  <span class="text-n-slate-11">
                    {{
                      item.minimo === item.maximo
                        ? formatMoney(item.minimo)
                        : `${formatMoney(item.minimo)} – ${formatMoney(item.maximo)}`
                    }}
                  </span>
                  <span class="text-n-slate-11">
                    {{ formatDate(item.ultima) }}
                  </span>
                </li>
              </ul>
            </div>
          </div>

          <!-- Follow-ups do ERP -->
          <div v-else class="flex flex-col gap-4">
            <FollowupList
              :items="list(followups.abertos)"
              :empty-text="t('OUTSIDER_AGENDA.FOLLOWUPS.EMPTY')"
            >
              <template #actions="{ item }">
                <Button
                  v-if="access.crm"
                  xs
                  slate
                  faded
                  icon="i-lucide-notebook-pen"
                  :label="t('OUTSIDER_AGENDA.ACTIONS.REGISTER')"
                  @click="registerFollowup(item)"
                />
              </template>
            </FollowupList>
            <FollowupList
              v-if="list(followups.recentes).length"
              :items="list(followups.recentes)"
            />
          </div>
        </template>
      </div>
    </main>
  </section>
</template>
