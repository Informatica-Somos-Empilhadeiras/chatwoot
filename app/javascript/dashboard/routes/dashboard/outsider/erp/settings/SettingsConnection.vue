<script setup>
// OUTSIDER: Configurações do ERP > Conexão (ligar, API, x-device-id, testar) e Empresas e unidades
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import SettingsCard from './SettingsCard.vue';
import { companyName } from '../erpStore';
import { useErpSettings, INPUT, INVALID } from './useErpSettings';

const { t } = useI18n();
const {
  form,
  companiesText,
  companyList,
  deviceId,
  testing,
  testResult,
  hasError,
  test,
} = useErpSettings();
</script>

<template>
  <SettingsCard
    :title="t('OUTSIDER_ERP.SETTINGS.CONNECTION')"
    :hint="t('OUTSIDER_ERP.SETTINGS.CONNECTION_HINT')"
  >
    <template #aside>
      <label class="flex items-center gap-2 text-sm text-n-slate-12 shrink-0">
        <Switch v-model="form.enabled" />
        {{ t('OUTSIDER_ERP.SETTINGS.ENABLED') }}
      </label>
    </template>
    <label class="flex flex-col gap-1 text-sm">
      <span class="text-n-slate-11">{{
        t('OUTSIDER_ERP.SETTINGS.BASE_URL')
      }}</span>
      <input
        v-model="form.base_url"
        type="text"
        :class="[INPUT, hasError('base_url') && INVALID]"
      />
      <span class="text-xs text-n-slate-10">{{
        t('OUTSIDER_ERP.SETTINGS.BASE_URL_HINT')
      }}</span>
    </label>
    <label class="flex flex-col gap-1 text-sm">
      <span class="text-n-slate-11">{{
        t('OUTSIDER_ERP.SETTINGS.DEVICE_ID')
      }}</span>
      <input
        v-model="deviceId"
        type="password"
        autocomplete="off"
        :class="[INPUT, hasError('device_id') && INVALID]"
        :placeholder="
          form.device_id_set ? t('OUTSIDER_ERP.SETTINGS.DEVICE_ID_SET') : ''
        "
      />
      <span class="text-xs text-n-slate-10">{{
        t('OUTSIDER_ERP.SETTINGS.DEVICE_ID_HINT')
      }}</span>
    </label>
    <div class="flex flex-wrap items-center gap-3">
      <Button
        type="button"
        size="sm"
        variant="faded"
        color="slate"
        icon="i-lucide-plug-zap"
        :label="t('OUTSIDER_ERP.SETTINGS.TEST')"
        :is-loading="testing"
        @click="test"
      />
      <span class="text-xs text-n-slate-10">{{
        t('OUTSIDER_ERP.SETTINGS.TEST_HINT')
      }}</span>
    </div>
    <div
      v-if="testResult"
      class="p-3 text-xs rounded-lg bg-n-alpha-1 text-n-slate-12"
    >
      <p v-if="testResult.error" class="mb-0 text-n-ruby-11">
        {{ testResult.error }}
      </p>
      <template v-else>
        <p class="mb-1">
          {{
            t('OUTSIDER_ERP.SETTINGS.TEST_ORDERS', {
              count: testResult.orders,
            })
          }}
          <span
            v-for="(count, company) in testResult.companies"
            :key="company"
            class="ml-2 text-n-slate-11"
          >
            {{ companyName(company) }}: {{ count }}
          </span>
        </p>
        <p class="mb-0 text-n-slate-11">
          {{ t('OUTSIDER_ERP.SETTINGS.TEST_SUBSTATUS') }}
          {{ (testResult.substatus || []).join(' · ') }}
        </p>
      </template>
    </div>
  </SettingsCard>

  <SettingsCard
    :title="t('OUTSIDER_ERP.SETTINGS_PAGES.COMPANIES')"
    :hint="t('OUTSIDER_ERP.SETTINGS_PAGES.COMPANIES_HINT')"
  >
    <label class="flex flex-col gap-1 text-sm">
      <span class="text-n-slate-11">{{
        t('OUTSIDER_ERP.SETTINGS.COMPANIES')
      }}</span>
      <input
        v-model="companiesText"
        type="text"
        :class="[INPUT, hasError('companies') && INVALID]"
      />
      <span class="text-xs text-n-slate-10">{{
        t('OUTSIDER_ERP.SETTINGS.COMPANIES_HINT')
      }}</span>
    </label>
    <div v-if="companyList.length" class="flex flex-col gap-1.5 text-sm">
      <span class="text-n-slate-11">{{
        t('OUTSIDER_ERP.SETTINGS.COMPANY_NAMES')
      }}</span>
      <label
        v-for="db in companyList"
        :key="db"
        class="grid items-center gap-x-2 gap-y-0.5 sm:grid-cols-[9rem_minmax(0,1fr)]"
      >
        <span class="text-xs truncate tabular-nums text-n-slate-10">
          {{ db }}
        </span>
        <input
          v-model="form.company_names[db]"
          type="text"
          maxlength="60"
          :placeholder="db"
          :class="INPUT"
        />
      </label>
      <span class="text-xs text-n-slate-10">{{
        t('OUTSIDER_ERP.SETTINGS.COMPANY_NAMES_HINT')
      }}</span>
    </div>
  </SettingsCard>
</template>
