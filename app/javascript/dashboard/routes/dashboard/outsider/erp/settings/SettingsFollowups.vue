<script setup>
// OUTSIDER (Agenda): Configurações do ERP > Follow-ups. Os follow-ups do Mais Prático (Agenda de Ligações) aparecem na
// Agenda do CRM, no negócio e nos documentos só para leitura. "Gravar follow-ups no ERP" deixa o Registrar concluir o
// follow-up lá e criar o próximo (como o app Mais Prático faz), só nas unidades marcadas. Começa desligado; piloto na
// Matriz. Reativar: quantos dias sem comprar põem o cliente na lista Reativar da Agenda.
import { useI18n } from 'vue-i18n';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import SettingsCard from './SettingsCard.vue';
import { companyName } from '../erpStore';
import { useErpSettings, INPUT } from './useErpSettings';

const { t } = useI18n();
const { form, companyList } = useErpSettings();

const toggleCompany = db => {
  const list = form.value.followup_companies || [];
  form.value.followup_companies = list.includes(db)
    ? list.filter(item => item !== db)
    : [...list, db];
};
</script>

<template>
  <SettingsCard
    :title="t('OUTSIDER_AGENDA.SETTINGS.WRITE_TITLE')"
    :hint="t('OUTSIDER_AGENDA.SETTINGS.WRITE_HINT')"
  >
    <template #aside>
      <label class="flex items-center gap-2 text-sm text-n-slate-12 shrink-0">
        <Switch v-model="form.followup_write_enabled" />
        {{ t('OUTSIDER_AGENDA.SETTINGS.WRITE_ENABLED') }}
      </label>
    </template>
    <div class="flex flex-col gap-2 text-sm">
      <span class="text-n-slate-11">
        {{ t('OUTSIDER_AGENDA.SETTINGS.COMPANIES') }}
      </span>
      <div class="flex flex-wrap gap-x-5 gap-y-2">
        <label
          v-for="db in companyList"
          :key="db"
          class="flex items-center gap-2 text-n-slate-12"
        >
          <input
            type="checkbox"
            :checked="(form.followup_companies || []).includes(db)"
            :disabled="!form.followup_write_enabled"
            @change="toggleCompany(db)"
          />
          {{ form.company_names[db] || companyName(db) }}
        </label>
      </div>
      <span class="text-xs text-n-slate-10">
        {{ t('OUTSIDER_AGENDA.SETTINGS.COMPANIES_HINT') }}
      </span>
    </div>
  </SettingsCard>
  <SettingsCard
    :title="t('OUTSIDER_AGENDA.SETTINGS.REACTIVATE_TITLE')"
    :hint="t('OUTSIDER_AGENDA.SETTINGS.REACTIVATE_HINT')"
  >
    <label class="flex items-center gap-2 text-sm text-n-slate-12">
      <input
        v-model.number="form.reactivate_days"
        type="number"
        min="30"
        max="730"
        :class="INPUT"
        class="w-24"
      />
      {{ t('OUTSIDER_AGENDA.SETTINGS.REACTIVATE_DAYS') }}
    </label>
  </SettingsCard>
</template>
