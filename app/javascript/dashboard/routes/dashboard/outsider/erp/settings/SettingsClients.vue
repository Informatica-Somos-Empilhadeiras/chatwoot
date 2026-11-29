<script setup>
// OUTSIDER: Configurações do ERP > Cadastro de clientes (pré-cadastro no Mais Prático pela função do ERP)
import { useI18n } from 'vue-i18n';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import SettingsCard from './SettingsCard.vue';
import { useErpSettings } from './useErpSettings';

const { t } = useI18n();
const { form } = useErpSettings();
</script>

<template>
  <SettingsCard
    :title="t('OUTSIDER_ERP.SETTINGS.CLIENT_WRITE')"
    :hint="t('OUTSIDER_ERP.SETTINGS.CLIENT_WRITE_HINT')"
  >
    <template #aside>
      <label class="flex items-center gap-2 text-sm text-n-slate-12 shrink-0">
        <Switch v-model="form.client_write_enabled" />
        {{ t('OUTSIDER_ERP.SETTINGS.CLIENT_WRITE_ENABLED') }}
      </label>
    </template>
  </SettingsCard>
</template>
