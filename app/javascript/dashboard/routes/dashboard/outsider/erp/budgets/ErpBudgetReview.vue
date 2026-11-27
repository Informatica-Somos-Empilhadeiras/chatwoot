<script setup>
// OUTSIDER: última etapa do orçamento: tudo o que vai para o Mais Prático, em blocos (cliente e vendedor, peças e
// serviços, pagamento e condições), cada um com "Alterar", que volta para a etapa dele. O que falta aparece no bloco.
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import ErpStepCard from '../components/ErpStepCard.vue';
import { formatMoney } from '../erpStore';
import {
  formatNumber,
  formatQty,
  lineTotal,
  parseNumber,
} from './budgetHelpers';
import { budgetLabels } from './budgetLabels';

const props = defineProps({
  budget: { type: Object, required: true },
  terms: { type: Object, required: true },
  items: { type: Array, required: true },
  options: { type: Object, default: () => ({}) },
  // o que falta em cada etapa (como no ErpStepper), na ordem das etapas
  missing: { type: Array, default: () => [] },
  readOnly: { type: Boolean, default: false },
});

const emit = defineEmits(['go']);

const { t } = useI18n();
const labels = computed(() => budgetLabels(props.terms, props.options));
const dash = value => value || '—';

const blocks = computed(() => [
  {
    step: 0,
    icon: 'i-lucide-user-round',
    title: t('OUTSIDER_ERP.STEPS.QUOTE.STEP_CUSTOMER'),
    facts: [
      [
        'CUSTOMER',
        props.budget.customer_code
          ? `${props.budget.customer_code} · ${props.budget.customer_name || ''}`
          : '',
      ],
      ['CONTACT', props.terms.contato],
      ['SELLER', labels.value.seller],
      ['GENERO', labels.value.genero],
      ['CUSTOMER_ORDER', props.terms.pedido_cliente],
    ],
  },
  {
    step: 2,
    icon: 'i-lucide-credit-card',
    title: t('OUTSIDER_ERP.STEPS.QUOTE.STEP_PAYMENT'),
    facts: [
      ['PAYMENT', labels.value.payment],
      [
        'FREIGHT',
        [
          labels.value.freight,
          formatMoney(parseNumber(props.terms.frete_valor)),
        ]
          .filter(Boolean)
          .join(' · '),
      ],
      [
        'DELIVERY_VALIDITY',
        [props.terms.prazo_entrega, props.terms.validade]
          .filter(Boolean)
          .join(' · '),
      ],
      ['WARRANTY', props.terms.garantia],
    ],
  },
]);
</script>

<template>
  <div class="flex flex-col gap-3" data-erp-budget-review>
    <template v-for="block in blocks" :key="block.step">
      <ErpStepCard
        :icon="
          missing[block.step]
            ? 'i-lucide-circle-alert'
            : 'i-lucide-circle-check'
        "
        :tone="missing[block.step] ? 'warn' : 'ok'"
        :title="block.title"
      >
        <template #action>
          <button
            v-if="!readOnly"
            type="button"
            class="flex items-center gap-1 p-0 text-sm font-medium text-n-brand hover:underline"
            :data-erp-review-edit="block.step"
            @click="emit('go', block.step)"
          >
            <Icon icon="i-lucide-pencil" class="size-3.5" />
            {{ t('OUTSIDER_ERP.STEPS.CHANGE') }}
          </button>
        </template>
        <p v-if="missing[block.step]" class="mb-0 text-sm text-n-ruby-11">
          {{ missing[block.step] }}
        </p>
        <dl class="grid grid-cols-2 mb-0 gap-x-4 gap-y-2 md:grid-cols-4">
          <div v-for="[key, value] in block.facts" :key="key" class="min-w-0">
            <dt class="text-[11px] uppercase tracking-wide text-n-slate-10">
              {{ t(`OUTSIDER_ERP.STEPS.FACTS.${key}`) }}
            </dt>
            <dd class="mb-0 text-sm break-words text-n-slate-12">
              {{ dash(value) }}
            </dd>
          </div>
        </dl>
        <p
          v-if="block.step === 2 && terms.observacoes"
          class="mb-0 text-xs whitespace-pre-line text-n-slate-11"
        >
          {{ t('OUTSIDER_ERP.STEPS.FACTS.NOTES') }}: {{ terms.observacoes }}
        </p>
      </ErpStepCard>

      <ErpStepCard
        v-if="block.step === 0"
        :icon="missing[1] ? 'i-lucide-circle-alert' : 'i-lucide-circle-check'"
        :tone="missing[1] ? 'warn' : 'ok'"
        :title="
          t('OUTSIDER_ERP.STEPS.QUOTE.ITEMS_COUNT', { count: items.length })
        "
      >
        <template #action>
          <button
            v-if="!readOnly"
            type="button"
            class="flex items-center gap-1 p-0 text-sm font-medium text-n-brand hover:underline"
            data-erp-review-edit="1"
            @click="emit('go', 1)"
          >
            <Icon icon="i-lucide-pencil" class="size-3.5" />
            {{ t('OUTSIDER_ERP.STEPS.CHANGE') }}
          </button>
        </template>
        <p v-if="missing[1]" class="mb-0 text-sm text-n-ruby-11">
          {{ missing[1] }}
        </p>
        <table
          v-if="items.length"
          class="w-full text-[13px] leading-5 border-collapse"
        >
          <tbody>
            <tr
              v-for="(item, index) in items"
              :key="`${item.codigo}-${index}`"
              class="border-b border-n-weak last:border-0"
            >
              <td
                class="w-16 py-1.5 pr-2 align-top tabular-nums text-n-slate-10"
              >
                {{ item.codigo }}
              </td>
              <td class="py-1.5 pr-2 align-top text-n-slate-12">
                {{ item.descricao }}
                <span
                  v-if="Number(item.tipo) === 1"
                  class="ml-1 px-1.5 py-px text-[10px] font-semibold rounded bg-n-blue-3 text-n-blue-11"
                >
                  {{ t('OUTSIDER_ERP.RECORDS.SERVICE') }}
                </span>
              </td>
              <td
                class="py-1.5 pr-2 text-right align-top whitespace-nowrap tabular-nums text-n-slate-10"
              >
                {{
                  `${formatQty(item.quantidade)} × ${formatNumber(parseNumber(item.preco))}`
                }}
                <template v-if="parseNumber(item.desconto)">
                  − {{ formatNumber(parseNumber(item.desconto), 0) }}%
                </template>
              </td>
              <td
                class="py-1.5 text-right align-top font-semibold whitespace-nowrap tabular-nums text-n-slate-12"
              >
                {{ formatNumber(lineTotal(item)) }}
              </td>
            </tr>
          </tbody>
        </table>
      </ErpStepCard>
    </template>
  </div>
</template>
