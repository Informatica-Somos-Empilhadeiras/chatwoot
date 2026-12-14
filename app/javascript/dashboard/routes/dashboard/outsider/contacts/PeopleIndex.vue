<script setup>
// OUTSIDER (Contatos > Pessoas): a lista só de pessoas (sem os grupos do WhatsApp). As empresas ficam em Contatos >
// Empresas. Filtros: todas, com empresa do ERP, sem empresa, minhas (conversas comigo); busca por nome, telefone ou
// e-mail; unidade do ERP e etiqueta. A linha abre a página da pessoa. "Nova pessoa" usa o cadastro do Chatwoot.
import { ref, computed, watch, onMounted } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRouter } from 'vue-router';
import { useAlert } from 'dashboard/composables';
import {
  DuplicateContactException,
  ExceptionWithMessage,
} from 'shared/helpers/CustomErrors';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import AgendaAPI from 'dashboard/api/outsider/agenda';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import CreateNewContactDialog from 'dashboard/components-next/Contacts/ContactsForm/CreateNewContactDialog.vue';
import { formatPhone } from '../voice/format';
import { companyName, erpState } from '../erp/erpStore';
import { allows } from '../access/accessStore';
import { dayLabel } from '../agenda/contactLog';
import { useContactActions } from '../agenda/contactActions';

const { t } = useI18n();
const router = useRouter();
const store = useStore();
const labels = useMapGetter('labels/getLabels');
const currentUser = useMapGetter('getCurrentUser');
const actions = useContactActions();

const FILTERS = ['all', 'with_company', 'without_company', 'mine'];
const filter = ref('all');
const search = ref('');
const company = ref('');
const label = ref('');
const page = ref(1);
const loading = ref(false);
const data = ref(null);
const createRef = ref(null);
let sequence = 0;
let timer = null;

const rows = computed(() => data.value?.payload || []);
const total = computed(() => data.value?.total || 0);
const pages = computed(() =>
  Math.max(1, Math.ceil(total.value / (data.value?.per_page || 25)))
);
const showCompanies = computed(() => erpState.enabled && allows('erp', 'view'));

const load = async () => {
  sequence += 1;
  const mine = sequence;
  loading.value = true;
  try {
    const response = await AgendaAPI.people({
      q: search.value.trim() || undefined,
      filter: filter.value,
      company: company.value || undefined,
      label: label.value || undefined,
      page: page.value,
    });
    if (mine === sequence) data.value = response.data;
  } catch {
    if (mine === sequence) useAlert(t('OUTSIDER_AGENDA.PEOPLE.FAILED'));
  } finally {
    if (mine === sequence) loading.value = false;
  }
};

watch([filter, company, label], () => {
  page.value = 1;
  load();
});
watch(page, load);
watch(search, () => {
  clearTimeout(timer);
  timer = setTimeout(() => {
    page.value = 1;
    load();
  }, 300);
});

onMounted(() => {
  load();
  if (!labels.value.length) store.dispatch('labels/get');
});

const responsible = row =>
  row.responsible?.id && row.responsible.id === currentUser.value?.id
    ? t('OUTSIDER_AGENDA.YOU')
    : row.responsible?.name || '—';

const lastConversation = row =>
  row.conversation?.last_activity_at
    ? dayLabel(t, row.conversation.last_activity_at)
    : '—';

const open = row => router.push(actions.personRoute(row.id));

const onCreate = async contact => {
  try {
    const created = await store.dispatch('contacts/create', contact);
    createRef.value?.onSuccess();
    useAlert(
      t('CONTACTS_LAYOUT.HEADER.ACTIONS.CONTACT_CREATION.SUCCESS_MESSAGE')
    );
    if (created?.id) router.push(actions.personRoute(created.id));
  } catch (error) {
    const prefix = 'CONTACTS_LAYOUT.HEADER.ACTIONS.CONTACT_CREATION';
    if (error instanceof DuplicateContactException) {
      const field = (error.data || []).includes('email')
        ? 'EMAIL_ADDRESS_DUPLICATE'
        : 'PHONE_NUMBER_DUPLICATE';
      useAlert(t(`${prefix}.${field}`));
    } else if (error instanceof ExceptionWithMessage) {
      useAlert(error.data);
    } else {
      useAlert(t(`${prefix}.ERROR_MESSAGE`));
    }
  }
};

const chip = active =>
  active
    ? 'bg-n-slate-12 text-n-slate-1 outline-n-slate-12'
    : 'bg-n-solid-1 text-n-slate-12 outline-n-weak hover:bg-n-alpha-2';

const SELECT =
  'pl-3 pr-8 py-2 mb-0 text-sm rounded-lg w-auto bg-n-solid-1 outline outline-1 -outline-offset-1 outline-n-weak';
</script>

<template>
  <section class="flex w-full h-full overflow-hidden bg-n-surface-1">
    <div class="flex flex-col w-full h-full">
      <header class="px-6">
        <div
          class="flex flex-wrap items-center justify-between w-full max-w-6xl gap-3 pt-6 pb-4 mx-auto"
        >
          <div class="flex flex-col min-w-0 gap-0.5">
            <span class="text-xs font-medium text-n-slate-11">
              {{ t('OUTSIDER_AGENDA.PEOPLE.SECTION') }}
            </span>
            <span class="text-xl font-medium truncate text-n-slate-12">
              {{ t('OUTSIDER_AGENDA.PEOPLE.TITLE') }}
            </span>
          </div>
          <Button
            teal
            icon="i-lucide-plus"
            :label="t('OUTSIDER_AGENDA.PEOPLE.NEW')"
            @click="createRef?.dialogRef.open()"
          />
        </div>
      </header>

      <main class="flex-1 px-6 overflow-y-auto">
        <div class="flex flex-col w-full max-w-6xl gap-4 pb-8 mx-auto">
          <div class="flex flex-wrap items-center gap-2">
            <button
              v-for="key in FILTERS"
              :key="key"
              type="button"
              class="inline-flex items-center gap-2 px-3 py-1.5 text-sm rounded-full outline outline-1 -outline-offset-1"
              :class="chip(filter === key)"
              :aria-pressed="filter === key"
              @click="filter = key"
            >
              {{ t(`OUTSIDER_AGENDA.PEOPLE.FILTERS.${key.toUpperCase()}`) }}
              <span
                v-if="data?.counts?.[key] !== undefined"
                class="text-xs opacity-70"
              >
                {{ data.counts[key].toLocaleString('pt-BR') }}
              </span>
            </button>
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
                :placeholder="t('OUTSIDER_AGENDA.PEOPLE.SEARCH')"
              />
            </label>
            <select
              v-if="showCompanies && erpState.companies.length > 1"
              v-model="company"
              :class="SELECT"
              :aria-label="t('OUTSIDER_AGENDA.PEOPLE.ALL_UNITS')"
            >
              <option value="">
                {{ t('OUTSIDER_AGENDA.PEOPLE.ALL_UNITS') }}
              </option>
              <option
                v-for="item in erpState.companies"
                :key="item"
                :value="item"
              >
                {{ companyName(item) }}
              </option>
            </select>
            <select
              v-if="labels.length"
              v-model="label"
              :class="SELECT"
              :aria-label="t('OUTSIDER_AGENDA.PEOPLE.LABELS')"
            >
              <option value="">{{ t('OUTSIDER_AGENDA.PEOPLE.LABELS') }}</option>
              <option v-for="item in labels" :key="item.id" :value="item.title">
                {{ item.title }}
              </option>
            </select>
          </div>

          <div
            class="flex flex-wrap items-center justify-between gap-2 text-xs text-n-slate-11"
          >
            <span>
              {{
                showCompanies
                  ? t('OUTSIDER_AGENDA.PEOPLE.ONLY_PEOPLE')
                  : t('OUTSIDER_AGENDA.PEOPLE.ONLY_PEOPLE_NO_ERP')
              }}
            </span>
            <span>
              {{
                t('OUTSIDER_AGENDA.PEOPLE.TOTAL', {
                  count: total.toLocaleString('pt-BR'),
                })
              }}
            </span>
          </div>

          <div v-if="loading && !data" class="flex justify-center p-8">
            <Spinner class="text-n-slate-10" />
          </div>
          <div
            v-else-if="!rows.length"
            class="flex flex-col items-center gap-3 p-10 text-center rounded-xl bg-n-alpha-1"
          >
            <Icon icon="i-lucide-users" class="size-10 text-n-slate-9" />
            <p class="max-w-md mb-0 text-sm text-n-slate-11">
              {{ t('OUTSIDER_AGENDA.PEOPLE.EMPTY') }}
            </p>
          </div>
          <div
            v-else
            class="overflow-hidden rounded-xl bg-n-solid-2 outline outline-1 -outline-offset-1 outline-n-container"
            :class="loading ? 'opacity-60' : ''"
          >
            <div
              class="hidden md:grid grid-cols-[minmax(0,1.6fr)_9rem_minmax(0,1.3fr)_9rem_7rem] gap-3 px-4 py-3 text-xs font-medium tracking-wide uppercase border-b text-n-slate-11 border-n-weak"
            >
              <span>{{ t('OUTSIDER_AGENDA.PEOPLE.COLUMNS.PERSON') }}</span>
              <span>{{ t('OUTSIDER_AGENDA.PEOPLE.COLUMNS.PHONE') }}</span>
              <span>{{ t('OUTSIDER_AGENDA.PEOPLE.COLUMNS.COMPANY') }}</span>
              <span>{{ t('OUTSIDER_AGENDA.PEOPLE.COLUMNS.RESPONSIBLE') }}</span>
              <span>{{ t('OUTSIDER_AGENDA.PEOPLE.COLUMNS.LAST') }}</span>
            </div>
            <ul class="flex flex-col mb-0 list-none divide-y divide-n-weak">
              <li
                v-for="row in rows"
                :key="row.id"
                class="grid items-center gap-3 px-4 py-2.5 cursor-pointer md:grid-cols-[minmax(0,1.6fr)_9rem_minmax(0,1.3fr)_9rem_7rem] hover:bg-n-alpha-1"
                role="link"
                tabindex="0"
                @click="open(row)"
                @keydown.enter="open(row)"
              >
                <span class="flex items-center min-w-0 gap-3">
                  <Avatar
                    :name="row.name || '?'"
                    :src="row.thumbnail || ''"
                    :size="32"
                    rounded-full
                  />
                  <span class="flex flex-col min-w-0">
                    <span class="text-sm truncate text-n-slate-12">
                      {{ row.name }}
                    </span>
                    <span class="text-xs truncate text-n-slate-11">
                      {{ row.job_title || row.email || '—' }}
                    </span>
                  </span>
                </span>
                <span class="text-sm truncate text-n-slate-12">
                  {{ formatPhone(row.phone_number) || '—' }}
                </span>
                <span class="flex items-center min-w-0 gap-1.5 text-sm">
                  <template v-if="row.company">
                    <Icon
                      icon="i-lucide-building-2"
                      class="size-4 shrink-0 text-n-slate-10"
                    />
                    <span class="truncate text-n-slate-12">
                      {{ row.company.nome }}
                    </span>
                  </template>
                  <span v-else class="truncate text-n-slate-10">
                    {{
                      row.company_name || t('OUTSIDER_AGENDA.PEOPLE.NO_COMPANY')
                    }}
                  </span>
                </span>
                <span class="text-sm truncate text-n-slate-12">
                  {{ responsible(row) }}
                </span>
                <span class="text-sm text-n-slate-12">
                  {{ lastConversation(row) }}
                </span>
              </li>
            </ul>
          </div>

          <div
            v-if="pages > 1"
            class="flex items-center justify-end gap-2 text-sm text-n-slate-11"
          >
            <Button
              xs
              slate
              faded
              icon="i-lucide-chevron-left"
              :disabled="page <= 1 || loading"
              @click="page -= 1"
            />
            {{ t('OUTSIDER_AGENDA.PEOPLE.PAGE', { page, pages }) }}
            <Button
              xs
              slate
              faded
              icon="i-lucide-chevron-right"
              :disabled="page >= pages || loading"
              @click="page += 1"
            />
          </div>
        </div>
      </main>
    </div>
    <CreateNewContactDialog ref="createRef" @create="onCreate" />
  </section>
</template>
