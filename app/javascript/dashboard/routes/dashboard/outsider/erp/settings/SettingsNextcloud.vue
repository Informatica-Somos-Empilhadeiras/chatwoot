<script setup>
// OUTSIDER: Configurações do ERP > Notas e fotos (Nextcloud): PDF das notas fiscais e fotos dos produtos
import { useI18n } from 'vue-i18n';
import SettingsCard from './SettingsCard.vue';
import { erpState } from '../erpStore';
import { useErpSettings, INPUT, INVALID } from './useErpSettings';

const { t } = useI18n();
const { form, nextcloudPassword, hasError } = useErpSettings();
</script>

<template>
  <SettingsCard
    :title="t('OUTSIDER_ERP.SETTINGS.NEXTCLOUD')"
    :hint="t('OUTSIDER_ERP.SETTINGS.NEXTCLOUD_HINT')"
  >
    <p
      class="mb-0 text-xs font-medium"
      :class="erpState.nextcloudInvoices ? 'text-n-teal-11' : 'text-n-amber-11'"
    >
      {{
        erpState.nextcloudInvoices
          ? t('OUTSIDER_ERP.SETTINGS.NEXTCLOUD_ON')
          : t('OUTSIDER_ERP.SETTINGS.NEXTCLOUD_OFF')
      }}
    </p>
    <label class="flex flex-col gap-1 text-sm">
      <span class="text-n-slate-11">{{
        t('OUTSIDER_ERP.SETTINGS.NEXTCLOUD_URL')
      }}</span>
      <input
        v-model="form.nextcloud_url"
        type="url"
        :placeholder="t('OUTSIDER_ERP.SETTINGS.NEXTCLOUD_URL_PLACEHOLDER')"
        :class="[INPUT, hasError('nextcloud_url') && INVALID]"
      />
    </label>
    <div class="grid gap-3 sm:grid-cols-2">
      <label class="flex flex-col gap-1 text-sm">
        <span class="text-n-slate-11">{{
          t('OUTSIDER_ERP.SETTINGS.NEXTCLOUD_USER')
        }}</span>
        <input
          v-model="form.nextcloud_user"
          autocomplete="off"
          :class="[INPUT, hasError('nextcloud_user') && INVALID]"
        />
      </label>
      <label class="flex flex-col gap-1 text-sm">
        <span class="text-n-slate-11">{{
          t('OUTSIDER_ERP.SETTINGS.NEXTCLOUD_PASSWORD')
        }}</span>
        <input
          v-model="nextcloudPassword"
          type="password"
          autocomplete="new-password"
          :class="INPUT"
          :placeholder="
            form.nextcloud_password_set
              ? t('OUTSIDER_ERP.SETTINGS.DEVICE_ID_SET')
              : ''
          "
        />
      </label>
    </div>
    <span class="-mt-2 text-xs text-n-slate-10">{{
      t('OUTSIDER_ERP.SETTINGS.NEXTCLOUD_PASSWORD_HINT')
    }}</span>
    <label class="flex flex-col gap-1 text-sm">
      <span class="text-n-slate-11">{{
        t('OUTSIDER_ERP.SETTINGS.NEXTCLOUD_FOLDER')
      }}</span>
      <input
        v-model="form.nextcloud_folder"
        :placeholder="t('OUTSIDER_ERP.SETTINGS.NEXTCLOUD_FOLDER_PLACEHOLDER')"
        :class="[INPUT, hasError('nextcloud_folder') && INVALID]"
      />
      <span class="text-xs text-n-slate-10">{{
        t('OUTSIDER_ERP.SETTINGS.NEXTCLOUD_FOLDER_HINT')
      }}</span>
    </label>
  </SettingsCard>

  <SettingsCard
    :title="t('OUTSIDER_ERP.SETTINGS_PAGES.PHOTOS')"
    :hint="t('OUTSIDER_ERP.SETTINGS_PAGES.PHOTOS_HINT')"
  >
    <label class="flex flex-col gap-1 text-sm">
      <span class="text-n-slate-11">{{
        t('OUTSIDER_ERP.SETTINGS.NEXTCLOUD_PHOTOS_FOLDER')
      }}</span>
      <input
        v-model="form.nextcloud_photos_folder"
        :placeholder="
          t('OUTSIDER_ERP.SETTINGS.NEXTCLOUD_PHOTOS_FOLDER_PLACEHOLDER')
        "
        :class="[INPUT, hasError('nextcloud_photos_folder') && INVALID]"
      />
      <span
        class="text-xs"
        :class="erpState.productPhotos ? 'text-n-teal-11' : 'text-n-slate-10'"
      >
        {{
          erpState.productPhotos
            ? t('OUTSIDER_ERP.SETTINGS.NEXTCLOUD_PHOTOS_ON')
            : t('OUTSIDER_ERP.SETTINGS.NEXTCLOUD_PHOTOS_FOLDER_HINT')
        }}
      </span>
    </label>
  </SettingsCard>
</template>
