<script setup>
// OUTSIDER: Configurações do ERP > Leitura e cache (espelho das OS e o que aparece: OS e orçamentos)
import { useI18n } from 'vue-i18n';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import SettingsCard from './SettingsCard.vue';
import { useErpSettings, INPUT } from './useErpSettings';

const { t } = useI18n();
const { form } = useErpSettings();
</script>

<template>
  <SettingsCard
    :title="t('OUTSIDER_ERP.SETTINGS.MIRROR')"
    :hint="t('OUTSIDER_ERP.SETTINGS.MIRROR_HINT')"
  >
    <div class="grid gap-3 sm:grid-cols-4">
      <label class="flex flex-col gap-1 text-sm">
        <span class="text-n-slate-11">{{
          t('OUTSIDER_ERP.SETTINGS.LOOKBACK')
        }}</span>
        <input
          v-model.number="form.lookback_days"
          type="number"
          min="1"
          max="730"
          :class="INPUT"
        />
      </label>
      <label class="flex flex-col gap-1 text-sm">
        <span class="text-n-slate-11">{{
          t('OUTSIDER_ERP.SETTINGS.FORWARD')
        }}</span>
        <input
          v-model.number="form.forward_days"
          type="number"
          min="0"
          max="730"
          :class="INPUT"
        />
      </label>
      <label class="flex flex-col gap-1 text-sm">
        <span class="text-n-slate-11">{{
          t('OUTSIDER_ERP.SETTINGS.DATE_TYPE')
        }}</span>
        <select v-model="form.date_type" :class="INPUT">
          <option value="DataEntrada">
            {{ t('OUTSIDER_ERP.SETTINGS.DATE_ENTRY') }}
          </option>
          <option value="DataPrevisao">
            {{ t('OUTSIDER_ERP.SETTINGS.DATE_FORECAST') }}
          </option>
          <option value="DataEntrega">
            {{ t('OUTSIDER_ERP.SETTINGS.DATE_DELIVERY') }}
          </option>
        </select>
      </label>
      <label class="flex flex-col gap-1 text-sm">
        <span class="text-n-slate-11">{{
          t('OUTSIDER_ERP.SETTINGS.CACHE')
        }}</span>
        <input
          v-model.number="form.cache_seconds"
          type="number"
          min="30"
          max="3600"
          :class="INPUT"
        />
      </label>
    </div>
  </SettingsCard>

  <SettingsCard
    :title="t('OUTSIDER_ERP.SETTINGS_PAGES.VISIBLE')"
    :hint="t('OUTSIDER_ERP.SETTINGS_PAGES.VISIBLE_HINT')"
  >
    <div class="flex flex-col gap-1">
      <label class="flex items-center gap-2 text-sm text-n-slate-12">
        <Switch v-model="form.orders_enabled" />
        {{ t('OUTSIDER_ERP.SETTINGS.ORDERS') }}
      </label>
      <p class="mb-0 text-xs text-n-slate-11">
        {{ t('OUTSIDER_ERP.SETTINGS.ORDERS_HINT') }}
      </p>
    </div>
    <div class="flex flex-wrap items-center gap-4">
      <label class="flex items-center gap-2 text-sm text-n-slate-12">
        <Switch v-model="form.quotes_enabled" />
        {{ t('OUTSIDER_ERP.SETTINGS.QUOTES') }}
      </label>
      <label class="flex items-center gap-2 text-sm">
        <span class="text-n-slate-11">{{
          t('OUTSIDER_ERP.SETTINGS.QUOTES_DAYS')
        }}</span>
        <input
          v-model.number="form.quotes_days"
          type="number"
          min="7"
          max="730"
          :class="INPUT"
          class="!w-24"
        />
      </label>
    </div>
  </SettingsCard>
</template>
