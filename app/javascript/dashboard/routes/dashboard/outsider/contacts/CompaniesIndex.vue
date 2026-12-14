<script setup>
// OUTSIDER (Contatos > Empresas): as empresas são os clientes do ERP das unidades (a mesma cópia da lista de clientes,
// sem consulta nova ao ERP a cada tecla). Busca por nome, fantasia, CNPJ/CPF ou cidade; escolha da unidade. A linha abre
// a página da empresa. Sem a integração do ERP ligada (ou sem acesso a ele), a tela explica e não lista nada.
import { ref, computed, watch, onMounted } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRouter } from 'vue-router';
import AgendaAPI from 'dashboard/api/outsider/agenda';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import { companyName, erpState } from '../erp/erpStore';
import { allows } from '../access/accessStore';
import { useContactActions } from '../agenda/contactActions';
import { initials } from './parts/initials';

const { t } = useI18n();
const router = useRouter();
const actions = useContactActions();

const search = ref('');
const company = ref('');
const loading = ref(false);
const failed = ref(false);
const rows = ref([]);
const units = ref([]);
let sequence = 0;
let timer = null;

const available = computed(() => erpState.enabled && allows('erp', 'view'));

const load = async () => {
  if (!available.value) return;
  sequence += 1;
  const mine = sequence;
  loading.value = true;
  try {
    const { data } = await AgendaAPI.companies({
      q: search.value.trim() || undefined,
      company: company.value || undefined,
    });
    if (mine !== sequence) return;
    rows.value = data.payload || [];
    units.value = data.companies || [];
    failed.value = false;
  } catch {
    if (mine === sequence) failed.value = true;
  } finally {
    if (mine === sequence) loading.value = false;
  }
};

watch(company, load);
watch(search, () => {
  clearTimeout(timer);
  timer = setTimeout(load, 300);
});
watch(available, value => value && load());
onMounted(load);

const open = row => router.push(actions.companyRoute(row.empresa, row.codigo));

const chip = active =>
  active
    ? 'bg-n-slate-12 text-n-slate-1 outline-n-slate-12'
    : 'bg-n-solid-1 text-n-slate-12 outline-n-weak hover:bg-n-alpha-2';
</script>

<template>
  <section class="flex w-full h-full overflow-hidden bg-n-surface-1">
    <div class="flex flex-col w-full h-full">
      <header class="px-6">
        <div class="flex flex-col w-full max-w-6xl gap-0.5 pt-6 pb-4 mx-auto">
          <span class="text-xs font-medium text-n-slate-11">
            {{ t('OUTSIDER_AGENDA.PEOPLE.SECTION') }}
          </span>
          <span class="text-xl font-medium truncate text-n-slate-12">
            {{ t('OUTSIDER_AGENDA.COMPANIES.TITLE') }}
          </span>
        </div>
      </header>

      <main class="flex-1 px-6 overflow-y-auto">
        <div class="flex flex-col w-full max-w-6xl gap-4 pb-8 mx-auto">
          <div
            v-if="!available"
            class="flex flex-col items-center gap-3 p-10 text-center rounded-xl bg-n-alpha-1"
          >
            <Icon icon="i-lucide-building-2" class="size-10 text-n-slate-9" />
            <p class="max-w-md mb-0 text-sm text-n-slate-11">
              {{ t('OUTSIDER_AGENDA.COMPANIES.NO_ERP') }}
            </p>
          </div>

          <template v-else>
            <div
              v-if="units.length > 1"
              class="flex flex-wrap items-center gap-2"
            >
              <button
                type="button"
                class="px-3 py-1.5 text-sm rounded-full outline outline-1 -outline-offset-1"
                :class="chip(!company)"
                @click="company = ''"
              >
                {{ t('OUTSIDER_AGENDA.COMPANIES.ALL_UNITS') }}
              </button>
              <button
                v-for="unit in units"
                :key="unit.key"
                type="button"
                class="px-3 py-1.5 text-sm rounded-full outline outline-1 -outline-offset-1"
                :class="chip(company === unit.key)"
                @click="company = unit.key"
              >
                {{ unit.name }}
              </button>
            </div>

            <label
              class="flex items-center max-w-md gap-2 px-3 py-2 mb-0 rounded-lg bg-n-solid-1 outline outline-1 -outline-offset-1 outline-n-weak"
            >
              <Icon icon="i-lucide-search" class="size-4 text-n-slate-10" />
              <input
                v-model="search"
                type="search"
                class="flex-1 min-w-0 p-0 mb-0 text-sm bg-transparent border-0 outline-none reset-base"
                :placeholder="t('OUTSIDER_AGENDA.COMPANIES.SEARCH')"
              />
            </label>

            <span class="text-xs text-n-slate-11">
              {{
                search.trim()
                  ? t('OUTSIDER_AGENDA.COMPANIES.FOUND', { count: rows.length })
                  : t('OUTSIDER_AGENDA.COMPANIES.HINT', { count: rows.length })
              }}
            </span>

            <div v-if="loading && !rows.length" class="flex justify-center p-8">
              <Spinner class="text-n-slate-10" />
            </div>
            <div
              v-else-if="failed || !rows.length"
              class="flex flex-col items-center gap-3 p-10 text-center rounded-xl bg-n-alpha-1"
            >
              <Icon
                :icon="failed ? 'i-lucide-triangle-alert' : 'i-lucide-building'"
                class="size-10 text-n-slate-9"
              />
              <p class="max-w-md mb-0 text-sm text-n-slate-11">
                {{
                  failed
                    ? t('OUTSIDER_AGENDA.ERP_DOWN')
                    : t('OUTSIDER_AGENDA.COMPANIES.EMPTY')
                }}
              </p>
            </div>
            <div
              v-else
              class="overflow-hidden rounded-xl bg-n-solid-2 outline outline-1 -outline-offset-1 outline-n-container"
              :class="loading ? 'opacity-60' : ''"
            >
              <div
                class="hidden md:grid grid-cols-[minmax(0,2fr)_10rem_minmax(0,1fr)_minmax(0,1fr)_7rem] gap-3 px-4 py-3 text-xs font-medium tracking-wide uppercase border-b text-n-slate-11 border-n-weak"
              >
                <span>{{
                  t('OUTSIDER_AGENDA.COMPANIES.COLUMNS.COMPANY')
                }}</span>
                <span>{{
                  t('OUTSIDER_AGENDA.COMPANIES.COLUMNS.DOCUMENT')
                }}</span>
                <span>{{ t('OUTSIDER_AGENDA.COMPANIES.COLUMNS.CITY') }}</span>
                <span>{{ t('OUTSIDER_AGENDA.COMPANIES.COLUMNS.UNIT') }}</span>
                <span>{{ t('OUTSIDER_AGENDA.COMPANIES.COLUMNS.PEOPLE') }}</span>
              </div>
              <ul class="flex flex-col mb-0 list-none divide-y divide-n-weak">
                <li
                  v-for="row in rows"
                  :key="`${row.empresa}:${row.codigo}`"
                  class="grid items-center gap-3 px-4 py-2.5 cursor-pointer md:grid-cols-[minmax(0,2fr)_10rem_minmax(0,1fr)_minmax(0,1fr)_7rem] hover:bg-n-alpha-1"
                  role="link"
                  tabindex="0"
                  @click="open(row)"
                  @keydown.enter="open(row)"
                >
                  <span class="flex items-center min-w-0 gap-3">
                    <span
                      class="inline-flex items-center justify-center text-xs font-medium rounded-lg size-8 shrink-0 bg-n-teal-3 text-n-teal-11"
                    >
                      {{ initials(row.fantasia || row.nome) }}
                    </span>
                    <span class="flex flex-col min-w-0">
                      <span class="text-sm truncate text-n-slate-12">
                        {{ row.fantasia || row.nome }}
                      </span>
                      <span class="text-xs truncate text-n-slate-11">
                        {{
                          t('OUTSIDER_AGENDA.COMPANY.ERP_CODE', {
                            code: row.codigo,
                          })
                        }}
                        <template v-if="row.fantasia && row.nome">
                          · {{ row.nome }}
                        </template>
                      </span>
                    </span>
                  </span>
                  <span class="text-sm truncate text-n-slate-12">
                    {{ row.documento || '—' }}
                  </span>
                  <span class="text-sm truncate text-n-slate-12">
                    {{ [row.cidade, row.uf].filter(Boolean).join('/') || '—' }}
                  </span>
                  <span class="text-sm truncate text-n-slate-11">
                    {{ companyName(row.empresa) }}
                  </span>
                  <span class="text-sm text-n-slate-11">
                    <Icon
                      v-if="row.contact_id"
                      icon="i-lucide-user-check"
                      class="size-4 text-n-teal-11"
                      :title="t('OUTSIDER_AGENDA.COMPANIES.HAS_PEOPLE')"
                    />
                    <template v-else>—</template>
                  </span>
                </li>
              </ul>
            </div>
          </template>
        </div>
      </main>
    </div>
  </section>
</template>
