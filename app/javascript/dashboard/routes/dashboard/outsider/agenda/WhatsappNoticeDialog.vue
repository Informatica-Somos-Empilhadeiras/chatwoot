<script setup>
// OUTSIDER (Agenda): "Avisar no WhatsApp". A ligação sai pelo número da central (ex.: (62) 4004-7158), diferente do
// WhatsApp da empresa, e o cliente pode não atender achando que é golpe ou cobrança. Aqui a pessoa manda, antes de
// ligar, uma mensagem pronta pela conversa do cliente (abre, reabre ou cria a conversa). Nada sai sozinho: a pessoa
// confere o texto e aperta Enviar. O WhatsApp não deixa criar o cartão de "ligação" sem a API oficial de chamadas.
import { ref, computed, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute, useRouter } from 'vue-router';
import { useAlert } from 'dashboard/composables';
import { useMapGetter } from 'dashboard/composables/store';
import { frontendURL } from 'dashboard/helper/URLHelper';
import AgendaAPI from 'dashboard/api/outsider/agenda';
import MessageAPI from 'dashboard/api/inbox/message';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { phone, currentLine } from '../voice/phone';
import { formatPhone } from '../voice/format';
import { whatsappNotice } from './contactActions';

const { t } = useI18n();
const route = useRoute();
const router = useRouter();
const currentUser = useMapGetter('getCurrentUser');

const dialogRef = ref(null);
const contact = ref(null);
const text = ref('');
const sending = ref(false);

const lineNumber = computed(() => {
  const line = phone.status !== 'off' ? currentLine() : null;
  return line?.number ? formatPhone(line.number) : '';
});

const firstName = value =>
  String(value || '')
    .trim()
    .split(/\s+/)[0] || '';

watch(
  () => whatsappNotice.request,
  value => {
    if (!value) return;
    whatsappNotice.request = null;
    contact.value = value.contact;
    text.value = lineNumber.value
      ? t('OUTSIDER_AGENDA.NOTICE.TEXT', {
          name: firstName(value.contact?.name),
          user: firstName(currentUser.value?.name),
          number: lineNumber.value,
        })
      : t('OUTSIDER_AGENDA.NOTICE.TEXT_NO_NUMBER', {
          name: firstName(value.contact?.name),
          user: firstName(currentUser.value?.name),
        });
    sending.value = false;
    dialogRef.value?.open();
  }
);

const send = async () => {
  if (sending.value || !text.value.trim() || !contact.value?.id) return;
  sending.value = true;
  try {
    const { data } = await AgendaAPI.openConversation(contact.value.id);
    await MessageAPI.create({
      conversationId: data.display_id,
      message: text.value.trim(),
      private: false,
    });
    useAlert(t('OUTSIDER_AGENDA.NOTICE.SENT'));
    dialogRef.value?.close();
    const path = frontendURL(
      `accounts/${route.params.accountId}/conversations/${data.display_id}`
    );
    if (route.path.includes('/conversations/')) router.push(path);
  } catch (error) {
    useAlert(
      error?.response?.data?.error === 'no_inbox'
        ? t('OUTSIDER_AGENDA.CONVERSATION.NO_INBOX')
        : t('OUTSIDER_AGENDA.NOTICE.FAILED')
    );
  } finally {
    sending.value = false;
  }
};
</script>

<template>
  <Dialog
    ref="dialogRef"
    :title="t('OUTSIDER_AGENDA.NOTICE.TITLE')"
    :description="
      contact
        ? t('OUTSIDER_AGENDA.NOTICE.DESCRIPTION', {
            name: contact.name,
            phone: formatPhone(contact.phone_number),
          })
        : ''
    "
    :confirm-button-label="t('OUTSIDER_AGENDA.NOTICE.SEND')"
    :disable-confirm-button="!text.trim()"
    :is-loading="sending"
    @confirm="send"
  >
    <div class="flex flex-col gap-3">
      <textarea
        v-model="text"
        rows="4"
        maxlength="1000"
        class="w-full !h-auto px-3 py-2 mb-0 text-sm rounded-lg resize-none bg-n-solid-1 outline outline-1 -outline-offset-1 outline-n-weak"
      />
      <p class="flex items-start gap-2 mb-0 text-xs text-n-slate-11">
        <Icon icon="i-lucide-info" class="mt-0.5 size-3.5 shrink-0" />
        {{ t('OUTSIDER_AGENDA.NOTICE.HINT') }}
      </p>
    </div>
  </Dialog>
</template>
