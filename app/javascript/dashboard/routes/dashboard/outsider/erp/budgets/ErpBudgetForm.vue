<script setup>
// OUTSIDER: formulário do rascunho do orçamento de peças e serviços, uma etapa por vez ("step", da gaveta): 0 = cliente do
// ERP (vem do vínculo do contato; "trocar" abre a lista de clientes), A/C, pedido do cliente, vendedor e gênero; 1 = peças
// e serviços; 2 = pagamento, frete, prazos e observações (a revisão é ErpBudgetReview). Quem salva é a gaveta
// (ErpBudgetDrawer), sozinha, a cada mudança. Cliente que ainda não existe no ERP: "Cadastrar cliente novo" (com a gravação
// de clientes ligada) e o novo já fica escolhido. "locked": o que não muda (edição de um orçamento já gravado: cliente,
// pedido do cliente e as condições que só a função de criar do ERP recebe).
import { ref, computed } from 'vue';
import { useI18n } from 'vue-i18n';
import ErpAPI from 'dashboard/api/outsider/erp';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import ErpPicker from '../components/ErpPicker.vue';
import ErpBudgetItems from './ErpBudgetItems.vue';
import ErpBudgetConditions from './ErpBudgetConditions.vue';
import ErpClientDialog from '../clients/ErpClientDialog.vue';
import ErpStepCard from '../components/ErpStepCard.vue';
import { erpState, withLoadingRetry, companyName } from '../erpStore';

const props = defineProps({
  budget: { type: Object, required: true },
  step: { type: Number, default: 0 },
  options: { type: Object, default: () => ({}) },
  contactId: { type: Number, default: null },
  readOnly: { type: Boolean, default: false },
  locked: { type: Array, default: () => [] },
});

const emit = defineEmits(['customer']);

const terms = defineModel('terms', { type: Object, default: () => ({}) });
const items = defineModel('items', { type: Array, default: () => [] });

const { t } = useI18n();
const itemsRef = ref(null);
const picking = ref(
  !props.budget.customer_code &&
    !props.readOnly &&
    !props.locked.includes('customer')
);
// cliente de outra unidade com itens já escolhidos: confirma antes (os códigos de produto são de cada unidade)
const pending = ref(null);

const initials = computed(() =>
  String(props.budget.customer_name || '?')
    .split(/\s+/)
    .slice(0, 2)
    .map(word => word[0])
    .join('')
    .toUpperCase()
);

// primeiro a unidade, depois o cliente dela (campos separados, para não abrir na unidade errada sem perceber)
const initialCompany = () => {
  if (props.budget.customer_code) return props.budget.company;
  return erpState.companies.length === 1 ? erpState.companies[0] : '';
};
const pickCompany = ref(initialCompany());

const searchCustomers = async q => {
  if (!pickCompany.value) return [];
  const { data } = await withLoadingRetry(() =>
    ErpAPI.customers(q, q ? null : props.contactId, pickCompany.value)
  );
  return (data.customers || []).filter(
    row => row.empresa === pickCompany.value
  );
};

const apply = (row, clearItems = false) => {
  emit('customer', {
    company: row.empresa,
    customer_code: row.codigo,
    customer_name: row.nome,
    ...(clearItems ? { items: [] } : {}),
  });
  pending.value = null;
  picking.value = false;
};

const choose = row => {
  if (row.empresa !== props.budget.company && items.value.length) {
    pending.value = row;
    return;
  }
  apply(row);
};

const clientDialog = ref(null);
// cliente novo, cadastrado agora no ERP: entra no orçamento como se tivesse sido escolhido na lista
const registerClient = () =>
  clientDialog.value?.open({
    company: pickCompany.value || props.budget.company,
    contactId: props.contactId,
    onCreated: customer => choose(customer),
  });

const INPUT =
  '!mb-0 w-full h-9 px-2.5 text-sm rounded-lg reset-base bg-n-solid-1 text-n-slate-12 outline outline-1 -outline-offset-1 outline-n-slate-6 focus:outline-n-brand disabled:opacity-70';
const LABEL =
  'flex flex-col gap-1 text-[11px] font-medium tracking-wide uppercase text-n-slate-10';

defineExpose({ focusSearch: () => itemsRef.value?.focusSearch() });
</script>

<template>
  <div v-if="step === 0" class="flex flex-col gap-4">
    <ErpStepCard
      icon="i-lucide-user-round"
      :title="t('OUTSIDER_ERP.STEPS.QUOTE.CUSTOMER_CARD')"
      :hint="t('OUTSIDER_ERP.STEPS.QUOTE.CUSTOMER_HINT')"
    >
      <div
        class="flex items-center gap-3 px-3 py-2.5 border rounded-xl border-n-weak bg-n-alpha-1"
        :class="{ '!border-n-ruby-7': !budget.customer_code && !readOnly }"
      >
        <span
          class="flex items-center justify-center text-sm font-semibold rounded-lg shrink-0 size-10 bg-n-teal-3 text-n-teal-11"
        >
          {{ initials }}
        </span>
        <div class="flex flex-col flex-1 min-w-0">
          <span
            v-if="budget.customer_code"
            class="text-sm font-semibold truncate text-n-slate-12"
          >
            {{ budget.customer_code }} · {{ budget.customer_name }}
          </span>
          <span v-else class="text-sm font-medium text-n-amber-11">
            {{ t('OUTSIDER_ERP.BUDGET.CUSTOMER.NONE') }}
          </span>
          <span
            v-if="budget.customer_code"
            class="text-xs truncate text-n-slate-10"
          >
            {{
              t('OUTSIDER_ERP.BUDGET.CUSTOMER.UNIT', {
                company: companyName(budget.company),
              })
            }}
          </span>
        </div>
        <button
          v-if="!readOnly && !locked.includes('customer')"
          type="button"
          class="text-sm font-medium shrink-0 text-n-brand hover:underline"
          @click="picking = !picking"
        >
          {{ t('OUTSIDER_ERP.BUDGET.CUSTOMER.CHANGE') }}
        </button>
        <Icon
          v-else-if="locked.includes('customer')"
          icon="i-lucide-lock"
          class="size-4 shrink-0 text-n-slate-10"
        />
      </div>

      <div v-if="picking" class="flex flex-col gap-2">
        <div class="grid gap-3 md:grid-cols-[minmax(0,1fr)_minmax(0,2fr)]">
          <label :class="LABEL">
            {{ t('OUTSIDER_ERP.BUDGET.CUSTOMER.STEP_UNIT') }}
            <select
              v-model="pickCompany"
              :class="INPUT"
              class="normal-case !pr-7 bg-[right_-1.25rem_center]"
              data-erp-budget-unit
            >
              <option value="" disabled>
                {{ t('OUTSIDER_ERP.BUDGET.CUSTOMER.PICK_UNIT') }}
              </option>
              <option v-for="db in erpState.companies" :key="db" :value="db">
                {{ companyName(db) }}
              </option>
            </select>
          </label>
          <div class="flex flex-col min-w-0 gap-1">
            <span :class="LABEL">
              {{ t('OUTSIDER_ERP.BUDGET.CUSTOMER.STEP_CUSTOMER') }}
            </span>
            <p
              v-if="!pickCompany"
              class="flex items-center h-9 px-2.5 mb-0 text-sm rounded-lg bg-n-alpha-1 text-n-slate-10"
              data-erp-budget-unit-first
            >
              {{ t('OUTSIDER_ERP.BUDGET.CUSTOMER.UNIT_FIRST') }}
            </p>
            <ErpPicker
              v-else
              :source="pickCompany"
              :search="searchCustomers"
              :row-key="row => `${row.empresa}:${row.codigo}`"
              :placeholder="t('OUTSIDER_ERP.CONTACT.FILTER_PLACEHOLDER')"
              :empty-text="t('OUTSIDER_ERP.CONTACT.NO_RESULTS')"
              @select="choose"
            >
              <template #row="{ row }">
                <span class="text-xs font-medium truncate text-n-slate-12">
                  {{ row.nome }}
                </span>
                <span class="text-xs truncate text-n-slate-10">
                  {{
                    [
                      `#${row.codigo}`,
                      row.fantasia,
                      row.cidade &&
                        [row.cidade, row.uf].filter(Boolean).join('/'),
                      row.documento,
                    ]
                      .filter(Boolean)
                      .join(' · ')
                  }}
                </span>
              </template>
            </ErpPicker>
          </div>
        </div>
        <button
          v-if="erpState.canRegisterClient && pickCompany"
          type="button"
          class="inline-flex items-center self-start gap-1.5 text-xs font-medium text-n-teal-11 hover:underline"
          @click="registerClient"
        >
          <Icon icon="i-lucide-user-plus" class="size-3.5" />
          {{ t('OUTSIDER_ERP.CLIENT.REGISTER_NEW') }}
        </button>
        <ErpClientDialog ref="clientDialog" />
        <div
          v-if="pending"
          class="flex flex-wrap items-center gap-3 p-3 text-sm rounded-lg bg-n-amber-2 text-n-amber-11"
        >
          <Icon icon="i-lucide-triangle-alert" class="size-4 shrink-0" />
          <span class="flex-1 min-w-[12rem]">
            {{
              t('OUTSIDER_ERP.BUDGET.CUSTOMER.OTHER_UNIT', {
                company: companyName(pending.empresa),
              })
            }}
          </span>
          <button
            type="button"
            class="font-medium underline"
            @click="apply(pending, true)"
          >
            {{ t('OUTSIDER_ERP.BUDGET.CUSTOMER.OTHER_UNIT_OK') }}
          </button>
          <button type="button" class="underline" @click="pending = null">
            {{ t('OUTSIDER_ERP.CANCEL') }}
          </button>
        </div>
      </div>
    </ErpStepCard>

    <ErpStepCard
      icon="i-lucide-contact-round"
      :title="t('OUTSIDER_ERP.STEPS.QUOTE.CONTACT_CARD')"
      :hint="t('OUTSIDER_ERP.STEPS.QUOTE.CONTACT_HINT')"
    >
      <div class="grid gap-3 sm:grid-cols-2">
        <label :class="LABEL">
          {{ t('OUTSIDER_ERP.BUDGET.TERMS.CONTATO') }}
          <input
            :value="terms.contato"
            maxlength="50"
            :disabled="readOnly"
            :class="INPUT"
            class="normal-case"
            @input="terms = { ...terms, contato: $event.target.value }"
          />
        </label>
        <label :class="LABEL">
          {{ t('OUTSIDER_ERP.BUDGET.TERMS.PEDIDO_CLIENTE') }}
          <input
            :value="terms.pedido_cliente"
            maxlength="20"
            :disabled="readOnly || locked.includes('pedido_cliente')"
            :placeholder="t('OUTSIDER_ERP.BUDGET.TERMS.OPTIONAL')"
            :class="INPUT"
            class="normal-case"
            @input="terms = { ...terms, pedido_cliente: $event.target.value }"
          />
        </label>
      </div>
    </ErpStepCard>

    <ErpStepCard
      icon="i-lucide-briefcase-business"
      :title="t('OUTSIDER_ERP.STEPS.QUOTE.SALE_CARD')"
      :hint="t('OUTSIDER_ERP.STEPS.QUOTE.SALE_HINT')"
    >
      <ErpBudgetConditions
        v-model="terms"
        part="sale"
        :options="options"
        :read-only="readOnly"
        :locked="locked"
      />
    </ErpStepCard>
  </div>

  <ErpStepCard
    v-else-if="step === 1"
    icon="i-lucide-package"
    :title="t('OUTSIDER_ERP.BUDGET.ITEMS.TITLE')"
    :hint="readOnly ? '' : t('OUTSIDER_ERP.BUDGET.ITEMS.HINT')"
  >
    <ErpBudgetItems
      ref="itemsRef"
      v-model="items"
      :company="budget.company"
      :read-only="readOnly"
      :discount-max="
        options.discount?.enabled ? options.discount.line_max : null
      "
    />
  </ErpStepCard>

  <ErpBudgetConditions
    v-else
    v-model="terms"
    part="payment"
    :options="options"
    :read-only="readOnly"
    :locked="locked"
  />
</template>
