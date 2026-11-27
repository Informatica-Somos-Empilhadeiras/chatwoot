<script setup>
// OUTSIDER: última etapa da Nova OS: tudo o que vai para o Mais Prático, em blocos (cliente e atendimento, máquina e
// defeito, peças e serviços), cada um com "Alterar", que volta para a etapa dele. O que falta aparece no bloco.
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import ErpStepCard from '../components/ErpStepCard.vue';
import { formatNumber, formatQty, parseNumber } from '../budgets/budgetHelpers';
import { formatFieldDate, orderLabels } from './orderHelpers';

const props = defineProps({
  draft: { type: Object, required: true },
  fields: { type: Object, required: true },
  items: { type: Array, required: true },
  options: { type: Object, default: () => ({}) },
  // o que falta em cada etapa, já em texto, na ordem das etapas
  missing: { type: Array, default: () => [] },
  readOnly: { type: Boolean, default: false },
});

const emit = defineEmits(['go']);

const { t } = useI18n();
const labels = computed(() => orderLabels(props.fields, props.options));
const classe = computed(
  () =>
    (props.options.classes || []).find(
      item => String(item.codigo) === String(props.fields.classe)
    )?.descricao || ''
);

const blocks = computed(() => [
  {
    step: 0,
    title: t('OUTSIDER_ERP.STEPS.ORDER.STEP_CUSTOMER'),
    facts: [
      [
        'CUSTOMER',
        props.draft.customer_code
          ? `${props.draft.customer_code} · ${props.draft.customer_name || ''}`
          : '',
      ],
      ['ATTENDANCE', props.fields.tipo_atendimento],
      ['CLASS', classe.value],
      ['FORECAST', formatFieldDate(props.fields.previsao)],
      ['DELIVERY', formatFieldDate(props.fields.entrega)],
    ],
  },
  {
    step: 1,
    title: t('OUTSIDER_ERP.STEPS.ORDER.STEP_MACHINE'),
    facts: [
      ['MACHINE', labels.value.machine],
      [
        'HOURS',
        [
          props.fields.horimetro,
          props.fields.maquina_parada
            ? t('OUTSIDER_ERP.ORDER_DRAFT.FIELDS.STOPPED')
            : t('OUTSIDER_ERP.ORDER_DRAFT.FIELDS.NORMAL'),
        ]
          .filter(Boolean)
          .join(' · '),
      ],
    ],
    texts: [
      ['DEFECTS', props.fields.defeitos],
      ['NOTES', props.fields.observacoes],
    ],
  },
]);
</script>

<template>
  <div class="flex flex-col gap-3" data-erp-order-review>
    <ErpStepCard
      v-for="block in blocks"
      :key="block.step"
      :icon="
        missing[block.step] ? 'i-lucide-circle-alert' : 'i-lucide-circle-check'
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
      <dl class="grid grid-cols-2 mb-0 gap-x-4 gap-y-2 md:grid-cols-3">
        <div v-for="[key, value] in block.facts" :key="key" class="min-w-0">
          <dt class="text-[11px] uppercase tracking-wide text-n-slate-10">
            {{ t(`OUTSIDER_ERP.STEPS.FACTS.${key}`) }}
          </dt>
          <dd class="mb-0 text-sm break-words text-n-slate-12">
            {{ value || '—' }}
          </dd>
        </div>
      </dl>
      <template v-for="[key, value] in block.texts || []" :key="key">
        <p
          v-if="value"
          class="mb-0 text-[13px] whitespace-pre-line text-n-slate-11"
        >
          <span class="font-medium text-n-slate-12">
            {{ t(`OUTSIDER_ERP.STEPS.FACTS.${key}`) }}:
          </span>
          {{ value }}
        </p>
      </template>
    </ErpStepCard>

    <ErpStepCard
      :icon="missing[2] ? 'i-lucide-circle-alert' : 'i-lucide-circle-check'"
      :tone="missing[2] ? 'warn' : 'ok'"
      :title="
        t('OUTSIDER_ERP.STEPS.QUOTE.ITEMS_COUNT', { count: items.length })
      "
    >
      <template #action>
        <button
          v-if="!readOnly"
          type="button"
          class="flex items-center gap-1 p-0 text-sm font-medium text-n-brand hover:underline"
          data-erp-review-edit="2"
          @click="emit('go', 2)"
        >
          <Icon icon="i-lucide-pencil" class="size-3.5" />
          {{ t('OUTSIDER_ERP.STEPS.CHANGE') }}
        </button>
      </template>
      <p v-if="missing[2]" class="mb-0 text-sm text-n-ruby-11">
        {{ missing[2] }}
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
            <td class="w-16 py-1.5 pr-2 align-top tabular-nums text-n-slate-10">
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
              class="py-1.5 text-right align-top whitespace-nowrap tabular-nums text-n-slate-10"
            >
              {{
                `${formatQty(item.quantidade)} × ${formatNumber(parseNumber(item.preco))}`
              }}
            </td>
          </tr>
        </tbody>
      </table>
    </ErpStepCard>
    <slot />
  </div>
</template>
