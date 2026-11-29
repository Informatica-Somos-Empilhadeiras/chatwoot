<script setup>
// OUTSIDER: Configurações do ERP > Mensagens de envio. Um seletor escolhe o documento (orçamento, relatório da OS,
// nota fiscal, contrato, ficha da máquina) e mostra só os textos dele; os campos são os mesmos de antes.
import { ref, computed, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import SettingsCard from './SettingsCard.vue';
import { MESSAGE_DOCS, docOfField } from './settingsPages';
import { useErpSettings, INPUT, TEXTAREA, INVALID } from './useErpSettings';

const { t } = useI18n();
const { form, errors, hasError } = useErpSettings();

const PLACEHOLDERS = {
  quote: 'QUOTE_PLACEHOLDERS',
  os: 'OS_PLACEHOLDERS',
  nf: 'NF_PLACEHOLDERS',
  contract: 'RENTAL_PLACEHOLDERS',
  machine: 'RENTAL_PLACEHOLDERS',
};

const doc = ref('quote');
// campo errado num documento: abre esse documento
watch(
  errors,
  list => {
    const found = list.map(docOfField).find(Boolean);
    if (found) doc.value = found;
  },
  { immediate: true }
);
const docInvalid = name =>
  errors.value.some(field => docOfField(field) === name);
// {numero}, {contato}... aparecem como estão (sem isto o vue-i18n trocava cada um por vazio: "Use , , e")
const LITERAL = Object.fromEntries(
  [
    'numero',
    'contato',
    'cliente',
    'total',
    'pagamento',
    'vendedor',
    'tecnico',
  ].map(name => [name, `{${name}}`])
);
const placeholders = computed(() =>
  t(`OUTSIDER_ERP.SETTINGS.${PLACEHOLDERS[doc.value]}`, LITERAL)
);
</script>

<template>
  <SettingsCard
    :title="t('OUTSIDER_ERP.SETTINGS_PAGES.MESSAGES')"
    :hint="t('OUTSIDER_ERP.SETTINGS_PAGES.MESSAGES_HINT')"
  >
    <div class="flex flex-wrap gap-1.5" data-erp-settings-docs>
      <button
        v-for="name in MESSAGE_DOCS"
        :key="name"
        type="button"
        class="flex items-center gap-1.5 h-8 px-3 text-[13px] rounded-full outline outline-1 -outline-offset-1 whitespace-nowrap"
        :class="
          doc === name
            ? 'bg-n-brand text-white outline-n-brand'
            : 'text-n-slate-11 outline-n-slate-6 hover:text-n-slate-12'
        "
        @click="doc = name"
      >
        {{ t(`OUTSIDER_ERP.SETTINGS_PAGES.DOCS.${name.toUpperCase()}`) }}
        <span v-if="docInvalid(name)" class="rounded-full size-2 bg-n-ruby-9" />
      </button>
    </div>
    <p class="mb-0 text-xs text-n-slate-10">{{ placeholders }}</p>
    <div class="grid gap-3" :class="doc === 'quote' && 'sm:grid-cols-2'">
      <label class="flex flex-col gap-1 text-sm">
        <span class="text-n-slate-11">{{
          t('OUTSIDER_ERP.SETTINGS.SEND_EMAIL_SUBJECT')
        }}</span>
        <input
          v-model="form[`${doc}_email_subject`]"
          maxlength="200"
          :class="[INPUT, hasError(`${doc}_email_subject`) && INVALID]"
        />
      </label>
      <label v-if="doc === 'quote'" class="flex flex-col gap-1 text-sm">
        <span class="text-n-slate-11">{{
          t('OUTSIDER_ERP.SETTINGS.QUOTE_REPLY_TO')
        }}</span>
        <input
          v-model="form.quote_reply_to"
          type="email"
          :placeholder="t('OUTSIDER_ERP.SETTINGS.QUOTE_REPLY_TO_PLACEHOLDER')"
          :class="[INPUT, hasError('quote_reply_to') && INVALID]"
        />
      </label>
    </div>
    <label class="flex flex-col gap-1 text-sm">
      <span class="text-n-slate-11">{{
        t('OUTSIDER_ERP.SETTINGS.SEND_EMAIL_BODY')
      }}</span>
      <textarea
        v-model="form[`${doc}_email_body`]"
        rows="6"
        maxlength="4000"
        :class="[TEXTAREA, hasError(`${doc}_email_body`) && INVALID]"
      />
    </label>
    <label class="flex flex-col gap-1 text-sm">
      <span class="text-n-slate-11">{{
        t('OUTSIDER_ERP.SETTINGS.SEND_WHATSAPP_TEXT')
      }}</span>
      <textarea
        v-model="form[`${doc}_whatsapp_text`]"
        rows="3"
        maxlength="2000"
        :class="[TEXTAREA, hasError(`${doc}_whatsapp_text`) && INVALID]"
      />
    </label>
  </SettingsCard>
</template>
