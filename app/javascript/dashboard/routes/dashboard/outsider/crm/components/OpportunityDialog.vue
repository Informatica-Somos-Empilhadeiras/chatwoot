<script setup>
// OUTSIDER: criar e editar oportunidade. O contato vem do Chatwoot (busca nos contatos da
// conta); unidade e pipeline só se escolhem na criação, porque trocar de unidade é encaminhamento.
// Consultores (2026-12): o contato é buscado enquanto se digita (telefone, última atividade e o cliente do ERP ligado);
// o responsável do negócio novo é sempre quem abre (gestor troca depois, editando); "Começar com: Orçamento no ERP"
// cria o negócio e já abre o orçamento por etapas na unidade do ERP da unidade do CRM, e o valor do negócio passa a
// seguir o orçamento (Outsider::Crm::ErpValue). Negócio com valor vindo do ERP não tem o valor digitado à mão.
import { ref, computed, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useMapGetter } from 'dashboard/composables/store';
import CrmAPI from 'dashboard/api/outsider/crm';
import ContactAPI from 'dashboard/api/contacts';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import { debounce } from '@chatwoot/utils';
import ErpAPI from 'dashboard/api/outsider/erp';
import CustomFieldInput from './CustomFieldInput.vue';
import ErpBudgetDrawer from '../../erp/budgets/ErpBudgetDrawer.vue';
import { erpState, companyName, erpErrorMessage } from '../../erp/erpStore';
import { companyForUnitName } from '../../erp/companyMatch';
import {
  centsToInput,
  errorMessage,
  erpSourceLabel,
  parseMoney,
} from '../helpers';
import { withCrmAccess } from '../crmStore';
import { askErpFollowup } from '../erpFollowup';

const props = defineProps({
  access: { type: Object, required: true },
  pipelines: { type: Array, required: true },
  agents: { type: Array, required: true },
});

const emit = defineEmits(['saved']);

const { t } = useI18n();
const currentUser = useMapGetter('getCurrentUser');

const dialogRef = ref(null);
const isSaving = ref(false);
const editing = ref(null);
// contato escolhido (objeto do Chatwoot) e a busca enquanto digita
const selectedContact = ref(null);
const contactQuery = ref('');
const contactResults = ref([]);
const contactSearching = ref(false);
const changingContact = ref(false);
// "Começar com": só o negócio ou já com o orçamento do ERP; a unidade do ERP do orçamento
const startWith = ref('deal');
const erpCompany = ref('');
const budgetDrawerRef = ref(null);
const createdDeal = ref(null);
const customFields = ref([]);
const lostReasons = ref([]);
// vindo da conversa: contato fixo e só as unidades onde o contato ainda não tem negócio aberto
const lockedContact = ref(false);
const allowedUnitIds = ref(null);

const emptyForm = () => ({
  contact_id: '',
  conversation_display_id: '',
  business_unit_id: props.access.units[0]?.id ?? '',
  pipeline_id: '',
  stage_id: '',
  title: '',
  value: '',
  expected_close_on: '',
  probability: '',
  owner_id: currentUser.value.id,
  status: 'open',
  lost_reason_id: '',
  custom_fields: {},
});

const form = ref(emptyForm());

const unitOptions = computed(() =>
  props.access.units
    .filter(
      unit =>
        editing.value ||
        !allowedUnitIds.value ||
        allowedUnitIds.value.includes(unit.id)
    )
    .map(unit => ({ value: unit.id, label: unit.name }))
);

const unitPipelines = computed(() =>
  props.pipelines.filter(
    pipeline =>
      pipeline.business_unit_id === form.value.business_unit_id &&
      (pipeline.active || pipeline.id === form.value.pipeline_id)
  )
);

const pipelineOptions = computed(() =>
  unitPipelines.value.map(pipeline => ({
    value: pipeline.id,
    label: pipeline.name,
  }))
);

const currentPipeline = computed(() =>
  props.pipelines.find(pipeline => pipeline.id === form.value.pipeline_id)
);

const stageOptions = computed(() =>
  (currentPipeline.value?.stages || []).map(stage => ({
    value: stage.id,
    label: stage.name,
  }))
);

const currentStage = computed(() =>
  currentPipeline.value?.stages.find(stage => stage.id === form.value.stage_id)
);

const canManageUnit = computed(
  () =>
    props.access.administrator ||
    props.access.units.some(
      unit => unit.id === form.value.business_unit_id && unit.role === 'manager'
    )
);

// sem os agentes com o CRM desligado (o responsável atual continua na lista)
const ownerOptions = computed(() =>
  withCrmAccess(props.agents, editing.value?.owner?.id).map(agent => ({
    value: agent.id,
    label: agent.name,
  }))
);

const ownerName = computed(() => currentUser.value?.name || '');

// orçamento do ERP pelo Novo negócio: ERP ligado, gravação de orçamento liberada para a pessoa
const canStartQuote = computed(
  () =>
    !editing.value &&
    erpState.enabled &&
    erpState.quotesEnabled &&
    erpState.canCreateQuote
);
const startOptions = computed(() =>
  [
    { key: 'deal', icon: 'i-lucide-square-kanban' },
    canStartQuote.value && { key: 'quote', icon: 'i-lucide-file-text' },
  ].filter(Boolean)
);
const erpCompanyOptions = computed(() =>
  (erpState.companies || []).map(db => ({ value: db, label: companyName(db) }))
);
const unitName = id =>
  props.access.units.find(unit => unit.id === id)?.name || '';
watch(
  () => [form.value.business_unit_id, erpState.companies],
  () => {
    if (editing.value) return;
    erpCompany.value =
      companyForUnitName(unitName(form.value.business_unit_id)) ||
      (erpState.companies.includes(erpCompany.value)
        ? erpCompany.value
        : erpState.companies[0] || '');
  },
  { immediate: true }
);
// o cliente do ERP do contato na unidade escolhida (o orçamento já abre com ele)
const contactErpLinks = contact =>
  (contact?.additional_attributes?.outsider_erp_clients || []).filter(
    row => row && row.empresa
  );
const erpClientInCompany = computed(() =>
  contactErpLinks(selectedContact.value).find(
    row => row.empresa === erpCompany.value
  )
);
const erpLinkText = row =>
  `${row.nome || row.codigo} · ${companyName(row.empresa)}`;

// negócio com o valor vindo do ERP: o valor não se digita
const valueFromErp = computed(
  () =>
    startWith.value === 'quote' || (editing.value && !!editing.value.erp_source)
);
const editingSource = computed(() =>
  editing.value ? erpSourceLabel(t, editing.value.erp_source) : null
);

const statusOptions = computed(() =>
  ['open', 'won', 'lost'].map(status => ({
    value: status,
    label: t(`OUTSIDER_CRM.STATUS.${status.toUpperCase()}`),
  }))
);

const lostReasonOptions = computed(() =>
  lostReasons.value
    .filter(reason => reason.active && reason.kind !== 'forward')
    .map(reason => ({ value: reason.id, label: reason.name }))
);

const readOnly = computed(() => editing.value && !editing.value.can_edit);

const isValid = computed(
  () =>
    form.value.title.trim() &&
    form.value.contact_id &&
    form.value.business_unit_id &&
    form.value.pipeline_id &&
    form.value.stage_id &&
    (valueFromErp.value || !Number.isNaN(parseMoney(form.value.value))) &&
    (startWith.value !== 'quote' || !!erpCompany.value)
);

// ao trocar de unidade ou pipeline, volta para o primeiro pipeline e a primeira etapa aberta
watch(
  () => form.value.business_unit_id,
  () => {
    if (editing.value) return;
    if (!unitPipelines.value.some(p => p.id === form.value.pipeline_id)) {
      form.value.pipeline_id = unitPipelines.value[0]?.id ?? '';
    }
  }
);

const ensureStage = () => {
  if (editing.value) return;
  const stages = currentPipeline.value?.stages || [];
  if (stages.some(stage => stage.id === form.value.stage_id)) return;
  form.value.stage_id =
    (stages.find(stage => stage.kind === 'open') || stages[0])?.id ?? '';
};

watch(() => form.value.pipeline_id, ensureStage);

let lastSearch = 0;
const searchContacts = async () => {
  const query = contactQuery.value.trim();
  lastSearch += 1;
  const mine = lastSearch;
  if (query.length < 2) {
    contactResults.value = [];
    contactSearching.value = false;
    return;
  }
  contactSearching.value = true;
  try {
    const { data } = await ContactAPI.search(query);
    if (mine === lastSearch) contactResults.value = data.payload.slice(0, 8);
  } catch (error) {
    if (mine === lastSearch) useAlert(errorMessage(t, error));
  } finally {
    if (mine === lastSearch) contactSearching.value = false;
  }
};
const searchLater = debounce(searchContacts, 300);
watch(contactQuery, () => {
  contactSearching.value = contactQuery.value.trim().length >= 2;
  searchLater();
});

const pickContact = contact => {
  selectedContact.value = contact;
  form.value.contact_id = contact.id;
  changingContact.value = false;
  contactQuery.value = '';
  contactResults.value = [];
};

const changeContact = () => {
  changingContact.value = true;
  contactQuery.value = '';
};

const lastActivity = contact =>
  contact.last_activity_at
    ? t('OUTSIDER_CRM.OPPORTUNITY.LAST_ACTIVITY', {
        date: new Date(contact.last_activity_at * 1000).toLocaleDateString(
          'pt-BR'
        ),
      })
    : '';

const loadSupportData = async () => {
  const [fieldsResponse, reasonsResponse] = await Promise.all([
    CrmAPI.getCustomFields(),
    CrmAPI.getLostReasons(),
  ]);
  customFields.value = fieldsResponse.data.filter(field => field.active);
  lostReasons.value = reasonsResponse.data;
  customFields.value
    .filter(field => field.field_type === 'checkbox')
    .forEach(field => {
      form.value.custom_fields[field.key] ??= false;
    });
};

// defaults pode trazer: business_unit_id, pipeline_id, stage_id (Kanban) ou
// contact, conversation_display_id e unit_ids (aba CRM da conversa)
const open = async (opportunity = null, defaults = {}) => {
  editing.value = opportunity;
  const { contact, unit_ids: unitIds, ...initial } = defaults;
  lockedContact.value = !!contact;
  allowedUnitIds.value = unitIds || null;
  startWith.value = 'deal';
  changingContact.value = false;
  contactQuery.value = '';
  contactResults.value = [];
  createdDeal.value = null;
  if (opportunity) {
    form.value = {
      ...emptyForm(),
      ...opportunity,
      value: centsToInput(opportunity.value_cents),
      expected_close_on: opportunity.expected_close_on || '',
      probability: opportunity.probability ?? '',
      owner_id: opportunity.owner?.id ?? '',
      lost_reason_id: opportunity.lost_reason_id ?? '',
      contact_id: opportunity.contact.id,
      custom_fields: { ...opportunity.custom_fields },
    };
    selectedContact.value = opportunity.contact;
  } else {
    // defaults vem do Kanban (unidade, pipeline e etapa da coluna) e é mantido se for válido
    // o responsável do negócio novo é sempre quem abre (o Kanban não escolhe outro)
    form.value = { ...emptyForm(), ...initial, owner_id: currentUser.value.id };
    selectedContact.value = contact || null;
    if (contact) form.value.contact_id = contact.id;
    if (unitIds?.length && !unitIds.includes(form.value.business_unit_id)) {
      form.value.business_unit_id = unitIds[0];
    }
    if (!unitPipelines.value.some(p => p.id === form.value.pipeline_id)) {
      form.value.pipeline_id = unitPipelines.value[0]?.id ?? '';
    }
    // o watch não dispara quando o pipeline é o mesmo da última vez
    ensureStage();
  }
  dialogRef.value?.open();
  try {
    await loadSupportData();
  } catch (error) {
    useAlert(errorMessage(t, error));
  }
};

const payload = () => {
  const data = {
    title: form.value.title.trim(),
    value: startWith.value === 'quote' ? 0 : parseMoney(form.value.value),
    expected_close_on: form.value.expected_close_on || null,
    probability:
      form.value.probability === '' ? null : Number(form.value.probability),
    stage_id: form.value.stage_id,
    owner_id: form.value.owner_id || null,
    custom_fields: Object.fromEntries(
      Object.entries(form.value.custom_fields).filter(
        ([, value]) => value !== '' && value !== null && value !== undefined
      )
    ),
  };
  if (editing.value) {
    // valor vindo do ERP: não manda o da tela (o servidor mantém o do orçamento)
    if (editing.value.erp_source) delete data.value;
    return {
      ...data,
      status: form.value.status,
      lost_reason_id: form.value.lost_reason_id || null,
    };
  }
  return {
    ...data,
    contact_id: form.value.contact_id,
    conversation_display_id: form.value.conversation_display_id || null,
    business_unit_id: form.value.business_unit_id,
    pipeline_id: form.value.pipeline_id,
  };
};

// negócio criado com "Orçamento no ERP": o rascunho já ligado ao negócio (o valor segue ele) e aberto por etapas
const openErpBudget = async deal => {
  try {
    const { data } = await ErpAPI.createBudget({
      contact_id: deal.contact?.id || form.value.contact_id,
      conversation_id: form.value.conversation_display_id || undefined,
      opportunity_id: deal.id,
      company: erpCompany.value,
      crm_value: true,
    });
    createdDeal.value = deal;
    budgetDrawerRef.value?.open(data.budget, { focus: true });
  } catch (error) {
    useAlert(erpErrorMessage(t, error));
  }
};

const save = async () => {
  if (!isValid.value || readOnly.value) return;
  isSaving.value = true;
  const wasEditing = !!editing.value;
  const before = editing.value?.status;
  try {
    const { data } = wasEditing
      ? await CrmAPI.updateOpportunity(editing.value.id, payload())
      : await CrmAPI.createOpportunity(payload());
    useAlert(
      wasEditing
        ? t('OUTSIDER_CRM.OPPORTUNITY.UPDATED')
        : t('OUTSIDER_CRM.OPPORTUNITY.CREATED', { code: data.code })
    );
    emit('saved', data);
    dialogRef.value?.close();
    // ganho/perdido com orçamento do ERP: pergunta o que fazer com ele; negócio novo com orçamento: abre o orçamento
    if (wasEditing && before !== data.status) askErpFollowup(data);
    if (!wasEditing && startWith.value === 'quote') await openErpBudget(data);
  } catch (error) {
    useAlert(errorMessage(t, error));
  } finally {
    isSaving.value = false;
  }
};

// o orçamento mudou: o negócio também (o valor), para as listas se atualizarem
const onBudgetChanged = () => {
  if (createdDeal.value) emit('saved', createdDeal.value);
};

defineExpose({ open });
</script>

<template>
  <ErpBudgetDrawer
    ref="budgetDrawerRef"
    :contact-id="createdDeal?.contact?.id || null"
    :opportunity-id="createdDeal?.id || null"
    @changed="onBudgetChanged"
  />
  <Dialog
    ref="dialogRef"
    :title="
      editing
        ? `${editing.code} · ${editing.title}`
        : t('OUTSIDER_CRM.OPPORTUNITY.NEW')
    "
    width="2xl"
    overflow-y-auto
    :confirm-button-label="
      startWith === 'quote'
        ? t('OUTSIDER_CRM.OPPORTUNITY.SAVE_AND_QUOTE')
        : t('OUTSIDER_CRM.SAVE')
    "
    :show-confirm-button="!readOnly"
    :is-loading="isSaving"
    :disable-confirm-button="!isValid"
    @confirm="save"
  >
    <div class="grid grid-cols-1 gap-4 sm:grid-cols-2">
      <div class="flex flex-col gap-1 sm:col-span-2">
        <span class="text-sm font-medium text-n-slate-12">
          {{ t('OUTSIDER_CRM.OPPORTUNITY.CONTACT') }}
        </span>
        <!-- contato escolhido -->
        <div
          v-if="selectedContact && !changingContact"
          class="flex items-center gap-3 px-3 py-2.5 rounded-lg bg-n-alpha-1 outline outline-1 -outline-offset-1 outline-n-weak"
        >
          <Avatar
            :name="selectedContact.name"
            :src="selectedContact.thumbnail"
            :size="32"
            rounded-full
          />
          <div class="flex flex-col flex-1 min-w-0">
            <span class="text-sm font-medium truncate text-n-slate-12">
              {{ selectedContact.name }}
            </span>
            <span class="text-xs truncate text-n-slate-11">
              {{ selectedContact.phone_number || selectedContact.email }}
              <template
                v-for="row in contactErpLinks(selectedContact)"
                :key="`${row.empresa}:${row.codigo}`"
              >
                ·
                <span class="text-n-teal-11">
                  {{
                    t('OUTSIDER_CRM.OPPORTUNITY.ERP_CLIENT', {
                      client: erpLinkText(row),
                    })
                  }}
                </span>
              </template>
            </span>
          </div>
          <button
            v-if="!editing && !lockedContact"
            type="button"
            class="text-sm font-medium text-n-blue-11 hover:underline"
            @click="changeContact"
          >
            {{ t('OUTSIDER_CRM.OPPORTUNITY.CHANGE_CONTACT') }}
          </button>
        </div>
        <!-- busca enquanto digita -->
        <template v-else>
          <div class="relative">
            <Icon
              icon="i-lucide-search"
              class="absolute -translate-y-1/2 pointer-events-none size-4 left-3 top-1/2 text-n-slate-10"
            />
            <input
              v-model="contactQuery"
              type="search"
              autocomplete="off"
              :placeholder="t('OUTSIDER_CRM.OPPORTUNITY.CONTACT_SEARCH')"
              class="!mb-0 w-full h-10 pl-9 pr-9 text-sm rounded-lg reset-base bg-n-alpha-black2 text-n-slate-12 outline outline-1 -outline-offset-1 outline-n-weak focus:outline-n-brand"
            />
            <Spinner
              v-if="contactSearching"
              class="absolute -translate-y-1/2 right-3 top-1/2 size-4 text-n-slate-10"
            />
          </div>
          <div
            v-if="contactResults.length"
            class="flex flex-col overflow-y-auto rounded-lg max-h-72 bg-n-alpha-1 outline outline-1 -outline-offset-1 outline-n-weak"
          >
            <button
              v-for="contact in contactResults"
              :key="contact.id"
              type="button"
              class="flex items-center gap-3 px-3 py-2 text-left border-t first:border-t-0 border-n-weak hover:bg-n-alpha-2"
              @click="pickContact(contact)"
            >
              <Avatar
                :name="contact.name"
                :src="contact.thumbnail"
                :size="28"
                rounded-full
              />
              <span class="flex flex-col flex-1 min-w-0">
                <span class="text-sm font-medium truncate text-n-slate-12">
                  {{ contact.name }}
                </span>
                <span class="text-xs truncate text-n-slate-11">
                  {{
                    [
                      contact.phone_number || contact.email,
                      lastActivity(contact),
                    ]
                      .filter(Boolean)
                      .join(' · ')
                  }}
                </span>
              </span>
              <span
                v-if="contactErpLinks(contact).length"
                class="px-2 py-0.5 text-xs rounded-full bg-n-teal-3 text-n-teal-11 truncate max-w-56"
              >
                {{
                  t('OUTSIDER_CRM.OPPORTUNITY.ERP_CLIENT', {
                    client: erpLinkText(contactErpLinks(contact)[0]),
                  })
                }}
              </span>
              <span
                v-else-if="erpState.enabled"
                class="px-2 py-0.5 text-xs rounded-full bg-n-alpha-2 text-n-slate-10 shrink-0"
              >
                {{ t('OUTSIDER_CRM.OPPORTUNITY.NO_ERP_CLIENT') }}
              </span>
            </button>
          </div>
          <span
            v-else-if="contactQuery.trim().length >= 2 && !contactSearching"
            class="text-xs text-n-slate-10"
          >
            {{ t('OUTSIDER_CRM.OPPORTUNITY.CONTACT_EMPTY') }}
          </span>
          <span v-else class="text-xs text-n-slate-10">
            {{ t('OUTSIDER_CRM.OPPORTUNITY.CONTACT_HINT') }}
          </span>
        </template>
      </div>

      <Input
        v-model="form.title"
        class="sm:col-span-2"
        :label="t('OUTSIDER_CRM.OPPORTUNITY.TITLE')"
        :placeholder="t('OUTSIDER_CRM.OPPORTUNITY.TITLE_PLACEHOLDER')"
        :disabled="readOnly"
      />

      <label class="flex flex-col gap-1">
        <span class="text-sm font-medium text-n-slate-12">
          {{ t('OUTSIDER_CRM.OPPORTUNITY.UNIT') }}
        </span>
        <Select
          v-model="form.business_unit_id"
          :options="unitOptions"
          :disabled="!!editing"
          class="!w-full [&>select]:w-full"
        />
      </label>

      <label class="flex flex-col gap-1">
        <span class="text-sm font-medium text-n-slate-12">
          {{ t('OUTSIDER_CRM.OPPORTUNITY.PIPELINE') }}
        </span>
        <Select
          v-model="form.pipeline_id"
          :options="pipelineOptions"
          :disabled="!!editing"
          :placeholder="t('OUTSIDER_CRM.OPPORTUNITY.NO_PIPELINE')"
          class="!w-full [&>select]:w-full"
        />
      </label>

      <label class="flex flex-col gap-1">
        <span class="text-sm font-medium text-n-slate-12">
          {{ t('OUTSIDER_CRM.OPPORTUNITY.STAGE') }}
        </span>
        <Select
          v-model="form.stage_id"
          :options="stageOptions"
          :disabled="readOnly"
          class="!w-full [&>select]:w-full"
        />
      </label>

      <label v-if="editing" class="flex flex-col gap-1">
        <span class="text-sm font-medium text-n-slate-12">
          {{ t('OUTSIDER_CRM.OPPORTUNITY.OWNER') }}
        </span>
        <Select
          v-model="form.owner_id"
          :options="ownerOptions"
          :disabled="readOnly || !canManageUnit"
          class="!w-full [&>select]:w-full"
        />
      </label>
      <div v-else class="flex flex-col gap-1">
        <span class="text-sm font-medium text-n-slate-12">
          {{ t('OUTSIDER_CRM.OPPORTUNITY.OWNER') }}
        </span>
        <div
          class="flex items-center h-10 gap-2 px-3 text-sm rounded-lg bg-n-alpha-1 text-n-slate-12 outline outline-1 -outline-offset-1 outline-n-weak"
        >
          <Avatar
            :name="ownerName"
            :src="currentUser?.avatar_url"
            :size="20"
            rounded-full
          />
          <span class="flex-1 truncate">
            {{ t('OUTSIDER_CRM.OPPORTUNITY.OWNER_YOU', { name: ownerName }) }}
          </span>
          <Icon icon="i-lucide-lock" class="size-3.5 text-n-slate-10" />
        </div>
        <span class="text-xs text-n-slate-10">
          {{ t('OUTSIDER_CRM.OPPORTUNITY.OWNER_LOCKED') }}
        </span>
      </div>

      <div
        v-if="startOptions.length > 1"
        class="flex flex-col gap-1 sm:col-span-2"
      >
        <span class="text-sm font-medium text-n-slate-12">
          {{ t('OUTSIDER_CRM.OPPORTUNITY.START.TITLE') }}
        </span>
        <div class="grid grid-cols-1 gap-2 sm:grid-cols-2" role="radiogroup">
          <button
            v-for="option in startOptions"
            :key="option.key"
            type="button"
            role="radio"
            :aria-checked="startWith === option.key"
            class="flex items-start gap-2.5 p-3 text-left rounded-lg outline outline-1 -outline-offset-1"
            :class="
              startWith === option.key
                ? 'outline-2 outline-n-teal-9 bg-n-teal-2'
                : 'outline-n-weak hover:bg-n-alpha-1'
            "
            @click="startWith = option.key"
          >
            <Icon
              :icon="option.icon"
              class="size-4 mt-0.5 shrink-0"
              :class="
                startWith === option.key ? 'text-n-teal-11' : 'text-n-slate-11'
              "
            />
            <span class="flex flex-col">
              <span class="text-sm font-medium text-n-slate-12">
                {{
                  t(
                    `OUTSIDER_CRM.OPPORTUNITY.START.${option.key.toUpperCase()}`
                  )
                }}
              </span>
              <span class="text-xs text-n-slate-11">
                {{
                  t(
                    `OUTSIDER_CRM.OPPORTUNITY.START.${option.key.toUpperCase()}_HINT`
                  )
                }}
              </span>
            </span>
          </button>
        </div>
      </div>

      <label v-if="startWith === 'quote'" class="flex flex-col gap-1">
        <span class="text-sm font-medium text-n-slate-12">
          {{ t('OUTSIDER_CRM.OPPORTUNITY.ERP_UNIT') }}
        </span>
        <Select
          v-model="erpCompany"
          :options="erpCompanyOptions"
          class="!w-full [&>select]:w-full"
        />
        <span class="text-xs text-n-slate-10">
          {{
            erpClientInCompany
              ? t('OUTSIDER_CRM.OPPORTUNITY.ERP_UNIT_CLIENT', {
                  client: erpClientInCompany.nome || erpClientInCompany.codigo,
                  code: erpClientInCompany.codigo,
                })
              : t('OUTSIDER_CRM.OPPORTUNITY.ERP_UNIT_NO_CLIENT')
          }}
        </span>
      </label>

      <div v-if="valueFromErp" class="flex flex-col gap-1">
        <span class="text-sm font-medium text-n-slate-12">
          {{ t('OUTSIDER_CRM.OPPORTUNITY.VALUE') }}
        </span>
        <div
          class="flex items-center h-10 gap-2 px-3 text-sm rounded-lg bg-n-alpha-1 text-n-slate-11 outline outline-1 -outline-offset-1 outline-n-weak"
        >
          <template v-if="editingSource">
            <span class="text-n-slate-12">{{ form.value || '0,00' }}</span>
            <span
              class="inline-flex items-center gap-1 px-1.5 py-0.5 text-xs rounded-md bg-n-blue-3 text-n-blue-11"
            >
              <Icon :icon="editingSource.icon" class="size-3" />
              {{ editingSource.label }}
            </span>
          </template>
          <template v-else>
            {{ t('OUTSIDER_CRM.OPPORTUNITY.VALUE_FROM_QUOTE') }}
          </template>
        </div>
        <span class="text-xs text-n-slate-10">
          {{ t('OUTSIDER_CRM.ERP_VALUE.HINT') }}
        </span>
      </div>
      <Input
        v-else
        v-model="form.value"
        :label="t('OUTSIDER_CRM.OPPORTUNITY.VALUE')"
        placeholder="0,00"
        :disabled="readOnly"
        :message-type="Number.isNaN(parseMoney(form.value)) ? 'error' : 'info'"
        :message="
          Number.isNaN(parseMoney(form.value))
            ? t('OUTSIDER_CRM.OPPORTUNITY.VALUE_INVALID')
            : ''
        "
      />

      <Input
        v-model="form.expected_close_on"
        type="date"
        :label="t('OUTSIDER_CRM.OPPORTUNITY.CLOSE_DATE')"
        :disabled="readOnly"
      />

      <Input
        v-model="form.probability"
        type="number"
        min="0"
        max="100"
        :label="t('OUTSIDER_CRM.OPPORTUNITY.PROBABILITY')"
        :placeholder="
          currentStage
            ? t('OUTSIDER_CRM.OPPORTUNITY.PROBABILITY_FROM_STAGE', {
                value: currentStage.probability,
              })
            : ''
        "
        :disabled="readOnly"
      />

      <template v-if="editing">
        <label class="flex flex-col gap-1">
          <span class="text-sm font-medium text-n-slate-12">
            {{ t('OUTSIDER_CRM.OPPORTUNITY.STATUS') }}
          </span>
          <Select
            v-model="form.status"
            :options="statusOptions"
            :disabled="readOnly || editing.status === 'forwarded'"
            class="!w-full [&>select]:w-full"
          />
        </label>
        <label v-if="form.status === 'lost'" class="flex flex-col gap-1">
          <span class="text-sm font-medium text-n-slate-12">
            {{ t('OUTSIDER_CRM.OPPORTUNITY.LOST_REASON') }}
          </span>
          <Select
            v-model="form.lost_reason_id"
            :options="lostReasonOptions"
            :disabled="readOnly"
            placeholder="—"
            class="!w-full [&>select]:w-full"
          />
        </label>
      </template>

      <CustomFieldInput
        v-for="field in customFields"
        :key="field.key"
        v-model="form.custom_fields[field.key]"
        :field="field"
        :disabled="readOnly"
      />
    </div>
  </Dialog>
</template>
