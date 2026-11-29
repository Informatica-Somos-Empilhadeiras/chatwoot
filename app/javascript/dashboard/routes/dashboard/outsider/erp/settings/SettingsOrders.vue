<script setup>
// OUTSIDER: Configurações do ERP > Ordens de serviço (gravar em OS que já existe e OS feitas no chat)
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import SettingsCard from './SettingsCard.vue';
import { companyName } from '../erpStore';
import { useErpSettings, INPUT, TEXTAREA, INVALID } from './useErpSettings';

const { t } = useI18n();
const {
  form,
  people,
  substatusText,
  companyList,
  confirmedText,
  hasError,
  toggleOrderCompany,
  addField,
  removeField,
} = useErpSettings();
</script>

<template>
  <SettingsCard
    :title="t('OUTSIDER_ERP.SETTINGS_PAGES.ORDER_WRITE')"
    :hint="t('OUTSIDER_ERP.SETTINGS.WRITE_HINT')"
  >
    <template #aside>
      <label class="flex items-center gap-2 text-sm text-n-slate-12 shrink-0">
        <Switch v-model="form.write_enabled" />
        {{ t('OUTSIDER_ERP.SETTINGS.WRITE_ENABLED') }}
      </label>
    </template>
    <label class="flex items-center gap-2 text-sm text-n-slate-12">
      <Switch v-model="form.note_on_change" />
      {{ t('OUTSIDER_ERP.SETTINGS.NOTE_ON_CHANGE') }}
    </label>
    <div class="flex flex-col gap-1 text-sm">
      <span class="text-n-slate-11">{{
        t('OUTSIDER_ERP.SETTINGS.CONFIRMED')
      }}</span>
      <span class="text-xs text-n-slate-10">{{ confirmedText }}</span>
    </div>
    <div class="flex flex-col gap-2 text-sm">
      <span class="text-n-slate-11">{{
        t('OUTSIDER_ERP.SETTINGS.EXTRA_FIELDS')
      }}</span>
      <span class="text-xs text-n-slate-10">{{
        t('OUTSIDER_ERP.SETTINGS.EXTRA_FIELDS_HINT')
      }}</span>
      <div
        v-for="(row, index) in form.extra_fields"
        :key="index"
        class="flex items-center gap-2"
      >
        <input
          v-model="row.field"
          type="text"
          :class="[INPUT, hasError('extra_fields') && INVALID]"
          class="!flex-1 !w-auto min-w-0"
          :placeholder="t('OUTSIDER_ERP.SETTINGS.FIELD_NAME')"
        />
        <input
          v-model="row.endpoint"
          type="text"
          :class="[INPUT, hasError('extra_fields') && INVALID]"
          class="!flex-1 !w-auto min-w-0"
          :placeholder="t('OUTSIDER_ERP.SETTINGS.FIELD_ENDPOINT')"
        />
        <Button
          type="button"
          size="sm"
          variant="ghost"
          color="ruby"
          icon="i-lucide-trash-2"
          :aria-label="t('OUTSIDER_ERP.SETTINGS.REMOVE')"
          @click="removeField(index)"
        />
      </div>
      <Button
        type="button"
        size="xs"
        variant="link"
        class="self-start"
        :label="t('OUTSIDER_ERP.SETTINGS.ADD_FIELD')"
        @click="addField"
      />
    </div>
    <label class="flex flex-col gap-1 text-sm">
      <span class="text-n-slate-11">{{
        t('OUTSIDER_ERP.SETTINGS.SUBSTATUS_LIST')
      }}</span>
      <textarea v-model="substatusText" rows="4" :class="TEXTAREA" />
      <span class="text-xs text-n-slate-10">{{
        t('OUTSIDER_ERP.SETTINGS.SUBSTATUS_HINT')
      }}</span>
    </label>
    <div class="grid gap-3 sm:grid-cols-2">
      <label class="flex flex-col gap-1 text-sm">
        <span class="text-n-slate-11">{{
          t('OUTSIDER_ERP.SETTINGS.ERP_USER')
        }}</span>
        <input
          v-model="form.erp_user_id"
          type="text"
          :class="[INPUT, hasError('erp_user_id') && INVALID]"
        />
        <span class="text-xs text-n-slate-10">{{
          t('OUTSIDER_ERP.SETTINGS.ERP_USER_HINT')
        }}</span>
      </label>
    </div>
    <details class="text-sm">
      <summary class="cursor-pointer text-n-slate-11">
        {{ t('OUTSIDER_ERP.SETTINGS.PEOPLE') }}
      </summary>
      <div class="flex flex-col gap-2 mt-2">
        <label
          v-for="person in people"
          :key="person.id"
          class="flex items-center justify-between gap-3"
        >
          <span class="truncate text-n-slate-12">{{ person.name }}</span>
          <input
            v-model="form.user_erp_ids[String(person.id)]"
            type="text"
            :class="INPUT"
            class="!w-28"
            :placeholder="form.erp_user_id"
          />
        </label>
      </div>
    </details>
  </SettingsCard>

  <!-- OS feita no chat: Nova OS e Converter orçamento em OS (Outsider::Erp::Orders::Creator), por unidade -->
  <SettingsCard
    :title="t('OUTSIDER_ERP.SETTINGS.ORDERS_WRITE')"
    :hint="t('OUTSIDER_ERP.SETTINGS.ORDERS_WRITE_HINT')"
    data-erp-settings-orders
  >
    <div class="flex flex-wrap gap-x-8 gap-y-3">
      <label class="flex items-center gap-2 text-sm text-n-slate-12">
        <Switch v-model="form.order_create_enabled" />
        {{ t('OUTSIDER_ERP.SETTINGS.ORDER_CREATE_ENABLED') }}
      </label>
      <label class="flex items-center gap-2 text-sm text-n-slate-12">
        <Switch v-model="form.quote_convert_enabled" />
        {{ t('OUTSIDER_ERP.SETTINGS.QUOTE_CONVERT_ENABLED') }}
      </label>
      <label class="flex items-center gap-2 text-sm text-n-slate-12">
        <Switch v-model="form.order_release_enabled" />
        {{ t('OUTSIDER_ERP.SETTINGS.ORDER_RELEASE_ENABLED') }}
      </label>
    </div>
    <div class="flex flex-col gap-2 text-sm">
      <span class="text-n-slate-11">{{
        t('OUTSIDER_ERP.SETTINGS.ORDER_COMPANIES')
      }}</span>
      <div class="flex flex-wrap gap-x-5 gap-y-2">
        <label
          v-for="db in companyList"
          :key="db"
          class="flex items-center gap-2 text-n-slate-12"
        >
          <input
            type="checkbox"
            :checked="(form.order_companies || []).includes(db)"
            @change="toggleOrderCompany(db)"
          />
          {{ form.company_names[db] || companyName(db) }}
        </label>
      </div>
      <span class="text-xs text-n-slate-10">{{
        t('OUTSIDER_ERP.SETTINGS.ORDER_COMPANIES_HINT')
      }}</span>
    </div>
  </SettingsCard>
</template>
