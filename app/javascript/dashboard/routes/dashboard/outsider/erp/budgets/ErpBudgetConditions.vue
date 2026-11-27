<script setup>
// OUTSIDER: condições do orçamento, em duas partes da tela por etapas: "sale" (gênero e vendedor, na etapa Cliente e
// vendedor) e "payment" (pagamento e frete, prazos e garantia, observações, na etapa Pagamento e condições). Já vêm com o
// padrão das Configurações; "Mais condições" abre o resto das "Demais Condições" do Mais Prático. Os totais ficam no
// resumo da gaveta (ErpBudgetSummary). "locked": campos que não mudam (na edição de um orçamento já gravado: pagamento,
// gênero, frete e valor do frete ficam como no ERP).
import { ref, computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import ErpStepCard from '../components/ErpStepCard.vue';

const props = defineProps({
  part: { type: String, required: true },
  options: { type: Object, default: () => ({}) },
  readOnly: { type: Boolean, default: false },
  locked: { type: Array, default: () => [] },
});

const terms = defineModel({ type: Object, default: () => ({}) });

const { t } = useI18n();
const MORE = [
  'reajuste',
  'icms',
  'ipi',
  'desc_frete',
  'armazenagem',
  'cancelamento',
];
const more = ref(MORE.some(key => terms.value[key]));

const set = (key, value) => {
  terms.value = { ...terms.value, [key]: value };
};

// a escolha gravada entra na lista mesmo se o ERP não a devolver (lista fora do ar ou código antigo)
const withCurrent = (list, value, label) => {
  const current = Number(value || 0);
  if (!current || list.some(item => item.codigo === current)) return list;
  return [{ codigo: current, descricao: label }, ...list];
};

const payments = computed(() =>
  withCurrent(
    props.options.payment_terms || [],
    terms.value.forma_pagto,
    t('OUTSIDER_ERP.BUDGET.TERMS.CODE', { code: terms.value.forma_pagto })
  )
);
const sellers = computed(() =>
  withCurrent(
    (props.options.sellers || []).map(item => ({
      codigo: item.codigo,
      descricao: item.nome,
    })),
    terms.value.vendedor,
    t('OUTSIDER_ERP.BUDGET.TERMS.CODE', { code: terms.value.vendedor })
  )
);

// formas de pagamento que o ERP não deixou ler: o motivo aparece embaixo, no lugar de só "Código 1"
const paymentError = computed(() =>
  (props.options.payment_terms || []).length
    ? ''
    : (props.options.payment_terms_errors || [])[0] || ''
);

// gênero só tem REVENDA: fica fixo na tela (o servidor grava sempre REVENDA)
const generos = computed(() => props.options.generos || []);
const fixedGenero = computed(() =>
  generos.value.length === 1 ? generos.value[0].codigo : null
);

const SELECTS = computed(() =>
  props.part === 'sale'
    ? [
        { key: 'vendedor', list: sellers.value, pick: true },
        { key: 'genero', list: generos.value, fixed: fixedGenero.value },
      ]
    : [
        { key: 'forma_pagto', list: payments.value, pick: true },
        { key: 'tipo_frete', list: props.options.fretes || [] },
      ]
);
// o que falta e fica em vermelho (o rodapé diz o motivo)
const bad = field =>
  field.pick &&
  !props.readOnly &&
  !Number(terms.value[field.key]) &&
  '!outline-n-ruby-9';

const INPUT =
  '!mb-0 w-full h-9 px-2.5 text-sm rounded-lg reset-base bg-n-solid-1 text-n-slate-12 outline outline-1 -outline-offset-1 outline-n-slate-6 focus:outline-n-brand disabled:opacity-70';
const LABEL =
  'flex flex-col gap-1 text-[11px] font-medium tracking-wide uppercase text-n-slate-10';
</script>

<template>
  <div v-if="part === 'sale'" class="grid gap-3 sm:grid-cols-2">
    <label v-for="field in SELECTS" :key="field.key" :class="LABEL">
      <span>
        {{ t(`OUTSIDER_ERP.BUDGET.TERMS.${field.key.toUpperCase()}`) }}
        <span v-if="field.pick" class="text-n-ruby-11">*</span>
      </span>
      <select
        v-if="field.list.length"
        :value="field.fixed ?? terms[field.key] ?? (field.pick ? 0 : '')"
        :disabled="
          readOnly || locked.includes(field.key) || field.fixed != null
        "
        :class="[INPUT, bad(field)]"
        class="normal-case !pr-7 bg-[right_-1.25rem_center]"
        :data-erp-term="field.key"
        @change="set(field.key, Number($event.target.value))"
      >
        <option v-if="field.pick" :value="0">
          {{ t('OUTSIDER_ERP.BUDGET.TERMS.PICK') }}
        </option>
        <option
          v-for="item in field.list"
          :key="item.codigo"
          :value="item.codigo"
        >
          {{ item.descricao || item.codigo }}
        </option>
      </select>
      <input
        v-else
        :value="terms[field.key]"
        type="number"
        min="0"
        :disabled="readOnly || locked.includes(field.key)"
        :placeholder="t('OUTSIDER_ERP.BUDGET.TERMS.CODE_PLACEHOLDER')"
        :class="[INPUT, bad(field)]"
        class="normal-case"
        @input="set(field.key, Number($event.target.value) || null)"
      />
    </label>
  </div>

  <div v-else class="flex flex-col gap-4">
    <ErpStepCard
      icon="i-lucide-credit-card"
      :title="t('OUTSIDER_ERP.STEPS.QUOTE.PAYMENT_CARD')"
      :hint="
        locked.includes('forma_pagto')
          ? t('OUTSIDER_ERP.STEPS.QUOTE.PAYMENT_LOCKED')
          : t('OUTSIDER_ERP.BUDGET.TERMS.DEFAULTS')
      "
    >
      <div class="grid gap-3 sm:grid-cols-3">
        <label v-for="field in SELECTS" :key="field.key" :class="LABEL">
          <span>
            {{ t(`OUTSIDER_ERP.BUDGET.TERMS.${field.key.toUpperCase()}`) }}
            <span v-if="field.pick" class="text-n-ruby-11">*</span>
          </span>
          <select
            v-if="field.list.length"
            :value="field.fixed ?? terms[field.key] ?? (field.pick ? 0 : '')"
            :disabled="
              readOnly || locked.includes(field.key) || field.fixed != null
            "
            :class="[INPUT, locked.includes(field.key) ? '' : bad(field)]"
            class="normal-case !pr-7 bg-[right_-1.25rem_center]"
            :data-erp-term="field.key"
            @change="set(field.key, Number($event.target.value))"
          >
            <option v-if="field.pick" :value="0">
              {{ t('OUTSIDER_ERP.BUDGET.TERMS.PICK') }}
            </option>
            <option
              v-for="item in field.list"
              :key="item.codigo"
              :value="item.codigo"
            >
              {{ item.descricao || item.codigo }}
            </option>
          </select>
          <input
            v-else
            :value="terms[field.key]"
            type="number"
            min="0"
            :disabled="readOnly || locked.includes(field.key)"
            :placeholder="t('OUTSIDER_ERP.BUDGET.TERMS.CODE_PLACEHOLDER')"
            :class="[INPUT, locked.includes(field.key) ? '' : bad(field)]"
            class="normal-case"
            @input="set(field.key, Number($event.target.value) || null)"
          />
        </label>
        <label :class="LABEL">
          {{ t('OUTSIDER_ERP.BUDGET.TERMS.FRETE_VALOR') }}
          <input
            :value="terms.frete_valor"
            inputmode="decimal"
            :disabled="readOnly || locked.includes('frete_valor')"
            :class="INPUT"
            class="text-right normal-case"
            @input="set('frete_valor', $event.target.value)"
          />
        </label>
      </div>
      <p
        v-if="paymentError"
        class="mb-0 -mt-1 text-xs text-n-amber-11"
        data-payment-error
      >
        {{
          t('OUTSIDER_ERP.BUDGET.TERMS.PAYMENT_ERROR', { error: paymentError })
        }}
      </p>
    </ErpStepCard>

    <ErpStepCard
      icon="i-lucide-calendar-clock"
      :title="t('OUTSIDER_ERP.STEPS.QUOTE.TERMS_CARD')"
      :hint="t('OUTSIDER_ERP.STEPS.QUOTE.TERMS_HINT')"
    >
      <div class="grid gap-3 sm:grid-cols-3">
        <label
          v-for="key in ['prazo_entrega', 'validade', 'garantia']"
          :key="key"
          :class="LABEL"
        >
          {{ t(`OUTSIDER_ERP.BUDGET.TERMS.${key.toUpperCase()}`) }}
          <input
            :value="terms[key]"
            :disabled="readOnly"
            maxlength="255"
            :class="INPUT"
            class="normal-case"
            @input="set(key, $event.target.value)"
          />
        </label>
      </div>
      <button
        v-if="!more"
        type="button"
        class="flex items-center self-start gap-1 p-0 text-sm font-medium text-n-brand hover:underline"
        @click="more = true"
      >
        <Icon icon="i-lucide-plus" class="size-4" />
        {{ t('OUTSIDER_ERP.STEPS.QUOTE.MORE') }}
      </button>
      <div v-else class="grid grid-cols-2 gap-3 md:grid-cols-3">
        <label v-for="key in MORE" :key="key" :class="LABEL">
          {{ t(`OUTSIDER_ERP.BUDGET.TERMS.${key.toUpperCase()}`) }}
          <input
            :value="terms[key]"
            :disabled="readOnly"
            :maxlength="key === 'desc_frete' ? 150 : 255"
            :class="INPUT"
            class="normal-case"
            @input="set(key, $event.target.value)"
          />
        </label>
      </div>
    </ErpStepCard>

    <ErpStepCard
      icon="i-lucide-notebook-pen"
      :title="t('OUTSIDER_ERP.STEPS.QUOTE.NOTES_CARD')"
      :hint="t('OUTSIDER_ERP.STEPS.QUOTE.NOTES_HINT')"
    >
      <textarea
        :value="terms.observacoes"
        rows="3"
        maxlength="2000"
        :disabled="readOnly"
        :aria-label="t('OUTSIDER_ERP.BUDGET.TERMS.OBSERVACOES')"
        class="!mb-0 w-full px-2.5 py-2 text-sm normal-case rounded-lg reset-base bg-n-solid-1 text-n-slate-12 outline outline-1 -outline-offset-1 outline-n-slate-6 focus:outline-n-brand disabled:opacity-70"
        @input="set('observacoes', $event.target.value)"
      />
    </ErpStepCard>
  </div>
</template>
