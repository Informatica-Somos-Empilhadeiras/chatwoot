<script setup>
// OUTSIDER: resumo do orçamento ao lado das etapas (cliente, vendedor, itens, pagamento) com os totais, que muda conforme
// a pessoa preenche. O que ainda não foi preenchido aparece apagado, com a etapa onde se preenche.
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { formatMoney } from '../erpStore';
import { budgetTotals } from './budgetHelpers';
import { budgetLabels } from './budgetLabels';

const props = defineProps({
  budget: { type: Object, required: true },
  terms: { type: Object, required: true },
  items: { type: Array, required: true },
  options: { type: Object, default: () => ({}) },
});

const { t } = useI18n();
const labels = computed(() => budgetLabels(props.terms, props.options));
const totals = computed(() =>
  budgetTotals(props.items, props.terms.frete_valor)
);
const rows = computed(() => [
  {
    key: 'CUSTOMER',
    value: props.budget.customer_code
      ? `${props.budget.customer_code} · ${props.budget.customer_name || ''}`
      : '',
    step: 1,
  },
  {
    key: 'SELLER',
    value: [labels.value.seller, labels.value.genero]
      .filter(Boolean)
      .join(' · '),
    step: 1,
  },
  {
    key: 'ITEMS',
    value: props.items.length
      ? t('OUTSIDER_ERP.STEPS.SUMMARY.ITEMS_COUNT', {
          count: props.items.length,
        })
      : '',
    step: 2,
  },
  {
    key: 'PAYMENT',
    value: labels.value.payment
      ? [labels.value.payment, labels.value.freight].filter(Boolean).join(' · ')
      : '',
    step: 3,
  },
]);
</script>

<template>
  <aside
    class="flex flex-col gap-3 p-4 text-sm border rounded-xl border-n-weak bg-n-solid-1"
    data-erp-budget-summary
  >
    <span
      class="text-[11px] font-semibold tracking-wider uppercase text-n-slate-10"
    >
      {{ t('OUTSIDER_ERP.STEPS.SUMMARY.QUOTE') }}
    </span>
    <dl class="flex flex-col gap-2.5 mb-0">
      <div v-for="row in rows" :key="row.key" class="min-w-0">
        <dt class="text-[11px] uppercase tracking-wide text-n-slate-10">
          {{ t(`OUTSIDER_ERP.STEPS.SUMMARY.${row.key}`) }}
        </dt>
        <dd
          class="mb-0 truncate"
          :class="row.value ? 'text-n-slate-12' : 'text-n-slate-9'"
          :title="row.value"
        >
          {{
            row.value ||
            t('OUTSIDER_ERP.STEPS.SUMMARY.IN_STEP', { step: row.step })
          }}
        </dd>
      </div>
    </dl>
    <div
      v-if="items.length"
      class="flex flex-col gap-1.5 pt-3 border-t border-n-weak"
    >
      <div class="flex justify-between text-n-slate-11">
        <span>{{ t('OUTSIDER_ERP.BUDGET.TOTALS.PARTS') }}</span>
        <span class="tabular-nums">{{ formatMoney(totals.parts) }}</span>
      </div>
      <div class="flex justify-between text-n-slate-11">
        <span>{{ t('OUTSIDER_ERP.BUDGET.TOTALS.SERVICES') }}</span>
        <span class="tabular-nums">{{ formatMoney(totals.services) }}</span>
      </div>
      <div v-if="totals.discounts" class="flex justify-between text-n-slate-11">
        <span>{{ t('OUTSIDER_ERP.BUDGET.TOTALS.DISCOUNTS') }}</span>
        <span class="tabular-nums text-n-ruby-11">
          − {{ formatMoney(totals.discounts) }}
        </span>
      </div>
      <div v-if="totals.freight" class="flex justify-between text-n-slate-11">
        <span>{{ t('OUTSIDER_ERP.BUDGET.TOTALS.FREIGHT') }}</span>
        <span class="tabular-nums">{{ formatMoney(totals.freight) }}</span>
      </div>
      <div
        class="flex items-baseline justify-between pt-2 mt-1 border-t border-n-weak"
      >
        <strong class="text-n-slate-12">
          {{ t('OUTSIDER_ERP.BUDGET.TOTALS.TOTAL') }}
        </strong>
        <strong
          class="text-lg tabular-nums text-n-slate-12"
          data-erp-budget-total
        >
          {{ formatMoney(totals.total) }}
        </strong>
      </div>
      <p class="mt-1 mb-0 text-xs text-n-slate-10">
        {{ t('OUTSIDER_ERP.BUDGET.TOTALS.TAXES') }}
      </p>
    </div>
  </aside>
</template>
