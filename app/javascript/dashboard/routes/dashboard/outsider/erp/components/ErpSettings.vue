<script setup>
// OUTSIDER: ERP > Configurações (só administradores). Um formulário só, dividido em páginas (settings/settingsPages.js):
// Conexão, Leitura e cache, Ordens de serviço, Orçamentos, Cadastro de clientes, Mensagens de envio e Notas e fotos.
// A página vem da aba (prop page); trocar de página não perde o que foi digitado, e Salvar (rodapé fixo) grava todas
// as páginas juntas, igual ao formulário antigo. Campos novos de gravação só entram com o nome do endpoint lido no
// DevTools numa ação real feita no ERP.
import { ref, computed, watch, onMounted, onBeforeUnmount } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useMapGetter } from 'dashboard/composables/store';
import ErpAPI from 'dashboard/api/outsider/erp';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import { loadErpStatus, erpErrorMessage } from '../erpStore';
import {
  SETTINGS_PAGES,
  settingsNav,
  pageOfField,
  pagesOf,
} from '../settings/settingsPages';
import { provideErpSettings } from '../settings/useErpSettings';
import SettingsConnection from '../settings/SettingsConnection.vue';
import SettingsReading from '../settings/SettingsReading.vue';
import SettingsOrders from '../settings/SettingsOrders.vue';
import SettingsQuotes from '../settings/SettingsQuotes.vue';
import SettingsClients from '../settings/SettingsClients.vue';
import SettingsFollowups from '../settings/SettingsFollowups.vue';
import SettingsMessages from '../settings/SettingsMessages.vue';
import SettingsNextcloud from '../settings/SettingsNextcloud.vue';

const props = defineProps({
  page: { type: String, default: 'cfg-conexao' },
});

const { t } = useI18n();
const accountId = useMapGetter('getCurrentAccountId');

const loading = ref(true);
const saving = ref(false);
const testing = ref(false);
const form = ref(null);
const people = ref([]);
const companiesText = ref('');
const substatusText = ref('');
const deviceId = ref('');
const nextcloudPassword = ref('');
const errors = ref([]);
const testResult = ref(null);
const loadError = ref('');
// formas de pagamento do ERP (lista para escolher a padrão do orçamento; sem lista, o campo vira número)
const paymentTerms = ref([]);
const paymentTermsError = ref('');
// gêneros da operação e tipos de frete (listas fixas do servidor) para os padrões do orçamento
const quoteLists = ref({});
const QUOTE_SELECTS = [
  {
    key: 'quote_tipo_frete',
    list: 'fretes',
    label: 'OUTSIDER_ERP.SETTINGS.QUOTE_TIPO_FRETE',
  },
  {
    key: 'quote_genero_operacao',
    list: 'generos',
    label: 'OUTSIDER_ERP.SETTINGS.QUOTE_GENERO',
  },
];

// as unidades digitadas acima, para dar nome a cada uma
const companyList = computed(() =>
  companiesText.value
    .split(/[\s,;]+/)
    .map(item => item.trim().toLowerCase())
    .filter(Boolean)
);

// o que Salvar manda (o mesmo de antes) e a cópia do último salvo, para saber o que mudou
const payload = () => ({
  ...form.value,
  companies: companiesText.value.split(/[\s,;]+/).filter(Boolean),
  substatus_options: substatusText.value.split('\n'),
  device_id: deviceId.value,
  nextcloud_password: nextcloudPassword.value,
});
const saved = ref({});
const snapshot = () => {
  saved.value = JSON.parse(JSON.stringify(payload()));
};

const fill = data => {
  form.value = {
    ...data.settings,
    extra_fields: (data.settings.extra_fields || []).map(row => ({ ...row })),
    user_erp_ids: { ...(data.settings.user_erp_ids || {}) },
    company_names: { ...(data.settings.company_names || {}) },
    order_companies: [...(data.settings.order_companies || [])],
    followup_companies: [...(data.settings.followup_companies || [])],
  };
  people.value = data.people || [];
  quoteLists.value = data.quote_lists || {};
  companiesText.value = (data.settings.companies || []).join(', ');
  substatusText.value = (data.settings.substatus_options || []).join('\n');
  deviceId.value = '';
  nextcloudPassword.value = '';
  snapshot();
};

const loadPaymentTerms = async () => {
  try {
    const { data } = await ErpAPI.paymentTerms();
    paymentTerms.value = data.payment_terms || [];
    paymentTermsError.value = paymentTerms.value.length
      ? ''
      : (data.errors || [])[0] || '';
  } catch (error) {
    paymentTerms.value = [];
    paymentTermsError.value = error?.response?.data?.error || '';
  }
};

// a forma de pagamento gravada entra na lista mesmo se o ERP não a devolver
const paymentOptions = computed(() => {
  const current = Number(form.value?.quote_forma_pagto || 0);
  const list = paymentTerms.value;
  if (!current || list.some(item => item.codigo === current)) return list;
  return [{ codigo: current, descricao: '' }, ...list];
});

const load = async () => {
  loading.value = true;
  loadError.value = '';
  try {
    const { data } = await ErpAPI.settings();
    fill(data);
    if (data.settings.enabled && data.settings.companies?.length)
      loadPaymentTerms();
  } catch (error) {
    // sem isto a tela ficava em branco quando o /settings falhava (form nulo, sem v-else)
    loadError.value = erpErrorMessage(t, error);
  } finally {
    loading.value = false;
  }
};

onMounted(load);

const hasError = key => errors.value.includes(key);

const save = async (extra = {}) => {
  saving.value = true;
  errors.value = [];
  try {
    const { data } = await ErpAPI.saveSettings({ ...payload(), ...extra });
    fill(data);
    await loadErpStatus(accountId.value);
    useAlert(t('OUTSIDER_ERP.SETTINGS.SAVED'));
  } catch (error) {
    errors.value = error?.response?.data?.fields || [];
    useAlert(
      errors.value.length
        ? t('OUTSIDER_ERP.SETTINGS.INVALID')
        : erpErrorMessage(t, error)
    );
  } finally {
    saving.value = false;
  }
};

// testa o que está na tela: salva antes (o teste do servidor usa a configuração gravada)
const test = async () => {
  testing.value = true;
  testResult.value = null;
  await save();
  if (errors.value.length) {
    testing.value = false;
    return;
  }
  try {
    const { data } = await ErpAPI.test();
    testResult.value = data;
  } catch (error) {
    testResult.value = { error: erpErrorMessage(t, error) };
  } finally {
    testing.value = false;
  }
};

// "SubStatus → UpdateSubStatusOS + GravaHistoricoSubStatusOS · Defeitos → UpdateDefeitos"
const confirmedText = computed(() =>
  [
    'SubStatus → UpdateSubStatusOS + GravaHistoricoSubStatusOS',
    ...Object.entries(form.value?.confirmed_fields || {}).map(
      ([field, endpoint]) => `${field} → ${endpoint}`
    ),
  ].join(' · ')
);

// OS feita no chat: unidades liberadas (marca e desmarca)
const toggleOrderCompany = db => {
  const list = form.value.order_companies || [];
  form.value.order_companies = list.includes(db)
    ? list.filter(item => item !== db)
    : [...list, db];
};

const addField = () =>
  form.value.extra_fields.push({ field: '', endpoint: '' });
const removeField = index => form.value.extra_fields.splice(index, 1);

// páginas com alteração não salva e com campo errado (o rodapé e as abas mostram)
const dirtyPages = computed(() => {
  if (!form.value) return [];
  const now = payload();
  const changed = Object.keys(now).filter(
    key =>
      JSON.stringify(now[key] ?? null) !==
      JSON.stringify(saved.value[key] ?? null)
  );
  return pagesOf(changed);
});
const errorPages = computed(() => pagesOf(errors.value));
watch(dirtyPages, value => {
  settingsNav.dirtyPages = value;
});
watch(errorPages, value => {
  settingsNav.errorPages = value;
});
onBeforeUnmount(() => {
  settingsNav.dirtyPages = [];
  settingsNav.errorPages = [];
});
const pageLabel = name => {
  const found = SETTINGS_PAGES.find(item => item.name === name);
  return found ? t(`OUTSIDER_ERP.SETTINGS_PAGES.${found.key}`) : '';
};
const dirtyText = computed(() =>
  t('OUTSIDER_ERP.SETTINGS_PAGES.DIRTY', {
    pages: dirtyPages.value.map(pageLabel).join(', '),
  })
);
const errorText = computed(() =>
  t('OUTSIDER_ERP.SETTINGS_PAGES.ERRORS', {
    pages: errorPages.value.map(pageLabel).join(', '),
  })
);

const PAGE_COMPONENTS = {
  'cfg-conexao': SettingsConnection,
  'cfg-leitura': SettingsReading,
  'cfg-os': SettingsOrders,
  'cfg-orcamentos': SettingsQuotes,
  'cfg-clientes': SettingsClients,
  'cfg-followups': SettingsFollowups,
  'cfg-mensagens': SettingsMessages,
  'cfg-nextcloud': SettingsNextcloud,
};
const pageComponent = computed(
  () => PAGE_COMPONENTS[props.page] || SettingsConnection
);

provideErpSettings({
  form,
  people,
  companiesText,
  substatusText,
  deviceId,
  nextcloudPassword,
  errors,
  testing,
  testResult,
  paymentTerms,
  paymentTermsError,
  paymentOptions,
  quoteLists,
  QUOTE_SELECTS,
  companyList,
  confirmedText,
  hasError,
  test,
  toggleOrderCompany,
  addField,
  removeField,
  pageOfField,
});
</script>

<template>
  <div v-if="loading" class="flex justify-center p-8">
    <Spinner class="text-n-slate-10" />
  </div>
  <form
    v-else-if="form"
    class="flex flex-col max-w-3xl gap-5"
    data-erp-settings
    :data-erp-settings-page="page"
    @submit.prevent="save()"
  >
    <component :is="pageComponent" />

    <!-- rodapé fixo: Salvar grava todas as páginas -->
    <div
      class="sticky bottom-0 z-10 flex flex-wrap items-center justify-between gap-3 py-3 border-t bg-n-surface-1 border-n-weak"
      data-erp-settings-footer
    >
      <span
        v-if="errorPages.length"
        class="flex items-center gap-1.5 text-xs text-n-ruby-11"
      >
        <Icon icon="i-lucide-circle-alert" class="size-4 shrink-0" />
        {{ errorText }}
      </span>
      <span
        v-else-if="dirtyPages.length"
        class="flex items-center gap-1.5 text-xs text-n-amber-11"
      >
        <span class="rounded-full size-2 shrink-0 bg-n-amber-9" />
        {{ dirtyText }}
      </span>
      <span v-else class="text-xs text-n-slate-10">
        {{ t('OUTSIDER_ERP.SETTINGS_PAGES.CLEAN') }}
      </span>
      <Button
        type="submit"
        :label="t('OUTSIDER_ERP.SETTINGS.SAVE')"
        :is-loading="saving"
      />
    </div>
  </form>
  <div
    v-else
    class="flex flex-col items-center gap-3 p-10 text-center rounded-xl bg-n-alpha-1"
  >
    <Icon icon="i-lucide-triangle-alert" class="size-8 text-n-ruby-9" />
    <p class="max-w-md mb-0 text-sm text-n-slate-11">{{ loadError }}</p>
    <Button
      type="button"
      size="sm"
      variant="faded"
      color="slate"
      icon="i-lucide-refresh-cw"
      :label="t('OUTSIDER_ERP.SETTINGS.RELOAD')"
      @click="load"
    />
  </div>
</template>
