<script setup>
// OUTSIDER: Configurações do ERP > Orçamentos (gravação no ERP, padrões do orçamento novo e desconto)
import { useI18n } from 'vue-i18n';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import SettingsCard from './SettingsCard.vue';
import { useErpSettings, INPUT } from './useErpSettings';

const { t } = useI18n();
const {
  form,
  paymentTerms,
  paymentTermsError,
  paymentOptions,
  quoteLists,
  QUOTE_SELECTS,
} = useErpSettings();
</script>

<template>
  <SettingsCard
    :title="t('OUTSIDER_ERP.SETTINGS.QUOTE_WRITE')"
    :hint="t('OUTSIDER_ERP.SETTINGS.QUOTE_WRITE_HINT')"
  >
    <template #aside>
      <label class="flex items-center gap-2 text-sm text-n-slate-12 shrink-0">
        <Switch v-model="form.quote_write_enabled" />
        {{ t('OUTSIDER_ERP.SETTINGS.QUOTE_WRITE_ENABLED') }}
      </label>
    </template>
    <label class="flex items-start gap-2 text-sm text-n-slate-12">
      <Switch v-model="form.quote_services_direct" class="mt-0.5" />
      <span class="flex flex-col">
        {{ t('OUTSIDER_ERP.SETTINGS.QUOTE_SERVICES_DIRECT') }}
        <span class="text-xs text-n-slate-10">
          {{ t('OUTSIDER_ERP.SETTINGS.QUOTE_SERVICES_DIRECT_HINT') }}
        </span>
      </span>
    </label>
    <label class="flex items-start gap-2 text-sm text-n-slate-12">
      <Switch v-model="form.quote_parts_direct" class="mt-0.5" />
      <span class="flex flex-col">
        {{ t('OUTSIDER_ERP.SETTINGS.QUOTE_PARTS_DIRECT') }}
        <span class="text-xs text-n-slate-10">
          {{ t('OUTSIDER_ERP.SETTINGS.QUOTE_PARTS_DIRECT_HINT') }}
        </span>
      </span>
    </label>
  </SettingsCard>

  <SettingsCard
    :title="t('OUTSIDER_ERP.SETTINGS_PAGES.QUOTE_DEFAULTS')"
    :hint="t('OUTSIDER_ERP.SETTINGS_PAGES.QUOTE_DEFAULTS_HINT')"
  >
    <div class="grid gap-3 sm:grid-cols-3">
      <label class="flex flex-col gap-1 text-sm">
        <span class="text-n-slate-11">{{
          t('OUTSIDER_ERP.SETTINGS.QUOTE_FORMA_PAGTO')
        }}</span>
        <select
          v-if="paymentTerms.length"
          v-model.number="form.quote_forma_pagto"
          :class="INPUT"
        >
          <option :value="0">
            {{ t('OUTSIDER_ERP.SETTINGS.QUOTE_FORMA_PAGTO_PICK') }}
          </option>
          <option
            v-for="item in paymentOptions"
            :key="item.codigo"
            :value="item.codigo"
          >
            {{ item.codigo }} · {{ item.descricao }}
          </option>
        </select>
        <input
          v-else
          v-model.number="form.quote_forma_pagto"
          type="number"
          min="0"
          :class="INPUT"
        />
        <span v-if="paymentTermsError" class="text-xs text-n-amber-11">{{
          t('OUTSIDER_ERP.SETTINGS.QUOTE_FORMA_PAGTO_ERROR', {
            error: paymentTermsError,
          })
        }}</span>
        <span v-else class="text-xs text-n-slate-10">{{
          t('OUTSIDER_ERP.SETTINGS.QUOTE_FORMA_PAGTO_HINT')
        }}</span>
      </label>
      <label
        v-for="field in QUOTE_SELECTS"
        :key="field.key"
        class="flex flex-col gap-1 text-sm"
      >
        <span class="text-n-slate-11">{{ t(field.label) }}</span>
        <select v-model.number="form[field.key]" :class="INPUT">
          <option
            v-for="item in quoteLists[field.list] || []"
            :key="item.codigo"
            :value="item.codigo"
          >
            {{ item.codigo }} · {{ item.descricao }}
          </option>
        </select>
      </label>
    </div>
    <div class="grid gap-3 sm:grid-cols-3">
      <label
        v-for="key in ['prazo_entrega', 'validade', 'garantia']"
        :key="key"
        class="flex flex-col gap-1 text-sm"
      >
        <span class="text-n-slate-11">{{
          t(`OUTSIDER_ERP.BUDGET.TERMS.${key.toUpperCase()}`)
        }}</span>
        <input
          v-model="form[`quote_${key}`]"
          maxlength="255"
          :placeholder="t('OUTSIDER_ERP.SETTINGS.QUOTE_DEFAULT_PLACEHOLDER')"
          :class="INPUT"
        />
      </label>
    </div>
  </SettingsCard>

  <SettingsCard
    :title="t('OUTSIDER_ERP.SETTINGS_PAGES.DISCOUNT')"
    :hint="t('OUTSIDER_ERP.SETTINGS.QUOTE_DISCOUNT_HINT')"
  >
    <template #aside>
      <label class="flex items-center gap-2 text-sm text-n-slate-12 shrink-0">
        <Switch v-model="form.quote_discount_approval" />
        {{ t('OUTSIDER_ERP.SETTINGS.QUOTE_DISCOUNT') }}
      </label>
    </template>
    <div v-if="form.quote_discount_approval" class="grid gap-3 sm:grid-cols-2">
      <label
        v-for="key in ['line', 'total']"
        :key="key"
        class="flex flex-col gap-1 text-sm"
      >
        <span class="text-n-slate-11">{{
          t(`OUTSIDER_ERP.SETTINGS.QUOTE_DISCOUNT_${key.toUpperCase()}`)
        }}</span>
        <input
          v-model.number="form[`quote_discount_${key}_max`]"
          type="number"
          min="0"
          max="100"
          :class="INPUT"
        />
      </label>
    </div>
  </SettingsCard>
</template>
