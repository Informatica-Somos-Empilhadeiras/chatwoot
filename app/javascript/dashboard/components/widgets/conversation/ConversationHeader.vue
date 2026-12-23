<script setup>
import { computed, ref } from 'vue';
import { useRoute } from 'vue-router';
import { useStore } from 'vuex';
import { useElementSize } from '@vueuse/core';
import BackButton from '../BackButton.vue';
import InboxName from '../InboxName.vue';
import MoreActions from './MoreActions.vue';
// OUTSIDER: Avatar trocado pelo ChannelAvatar (selo do canal)
import SLACardLabel from './components/SLACardLabel.vue';
import ConversationCallButton from './ConversationCallButton.vue';
import ConversationSearchButton from './outsider/ConversationSearchButton.vue'; // OUTSIDER: busca na conversa
import OutsiderHeaderCallButton from 'dashboard/routes/dashboard/outsider/voice/HeaderCallButton.vue'; // OUTSIDER: ligar pelo telefone do CRM
import ChannelAvatar from 'dashboard/components-next/outsider/whatsappLook/ChannelAvatar.vue'; // OUTSIDER: selo do canal
import HeaderOwnerPill from 'dashboard/components-next/outsider/whatsappLook/HeaderOwnerPill.vue'; // OUTSIDER: quem está com a conversa
import { useContactPanelToggle } from 'dashboard/composables/outsider/useContactPanelToggle'; // OUTSIDER
import { useWindowSize } from '@vueuse/core'; // OUTSIDER (app Somos Chat)
import MobileChatHeader from 'dashboard/routes/dashboard/outsider/app/MobileChatHeader.vue'; // OUTSIDER (app Somos Chat)
import wootConstants from 'dashboard/constants/globals';
import { conversationListPageURL } from 'dashboard/helper/URLHelper';
import { snoozedReopenTime } from 'dashboard/helper/snoozeHelpers';
import { useInbox } from 'dashboard/composables/useInbox';
import { useAlert } from 'dashboard/composables';
import { useI18n } from 'vue-i18n';
import { copyTextToClipboard } from 'shared/helpers/clipboard';

const props = defineProps({
  chat: {
    type: Object,
    default: () => ({}),
  },
  showBackButton: {
    type: Boolean,
    default: false,
  },
});

const { toggleContactPanel } = useContactPanelToggle(); // OUTSIDER: foto/nome abrem o painel do contato
// OUTSIDER (app Somos Chat): no celular o topo é o do WhatsApp (MobileChatHeader)
const { width: windowWidth } = useWindowSize();
const isPhone = computed(() => windowWidth.value < 768);

const { t } = useI18n();
const store = useStore();
const route = useRoute();
const conversationHeader = ref(null);
const { width } = useElementSize(conversationHeader);
const { isAWebWidgetInbox } = useInbox();

const currentChat = computed(() => store.getters.getSelectedChat);
const accountId = computed(() => store.getters.getCurrentAccountId);

const chatMetadata = computed(() => props.chat.meta);

const backButtonUrl = computed(() => {
  const {
    params: { inbox_id: inboxId, label, teamId, id: customViewId },
    name,
  } = route;

  const conversationTypeMap = {
    conversation_through_mentions: 'mention',
    conversation_through_participating: 'participating',
    conversation_through_unattended: 'unattended',
  };
  return conversationListPageURL({
    accountId: accountId.value,
    inboxId,
    label,
    teamId,
    conversationType: conversationTypeMap[name],
    customViewId,
  });
});

const isHMACVerified = computed(() => {
  if (!isAWebWidgetInbox.value) {
    return true;
  }
  return chatMetadata.value.hmac_verified;
});

const currentContact = computed(() =>
  store.getters['contacts/getContact'](props.chat.meta.sender.id)
);

const isSnoozed = computed(
  () => currentChat.value.status === wootConstants.STATUS_TYPE.SNOOZED
);

const snoozedDisplayText = computed(() => {
  const { snoozed_until: snoozedUntil } = currentChat.value;
  if (snoozedUntil) {
    return `${t('CONVERSATION.HEADER.SNOOZED_UNTIL')} ${snoozedReopenTime(snoozedUntil)}`;
  }
  return t('CONVERSATION.HEADER.SNOOZED_UNTIL_NEXT_REPLY');
});

const inbox = computed(() => {
  const { inbox_id: inboxId } = props.chat;
  return store.getters['inboxes/getInbox'](inboxId);
});

const hasMultipleInboxes = computed(
  () => store.getters['inboxes/getInboxes'].length > 1
);

const hasSlaPolicyId = computed(
  () => props.chat?.applied_sla?.id && !currentContact.value?.blocked
);

const copyConversationId = async () => {
  try {
    await copyTextToClipboard(String(props.chat.id));
    useAlert(t('CONVERSATION.HEADER.COPY_ID_SUCCESS'));
  } catch (error) {
    // error
  }
};
</script>

<template>
  <div
    ref="conversationHeader"
    class="flex flex-col gap-3 items-center justify-between flex-1 w-full min-w-0 xl:flex-row px-3 pt-3 pb-2 h-24 xl:h-12 outsider-conv-header"
    :class="{ 'outsider-conv-header--phone': isPhone }"
  >
    <!-- OUTSIDER (app Somos Chat): topo do WhatsApp no celular -->
    <MobileChatHeader
      v-if="isPhone"
      :chat="currentChat"
      :inbox="inbox"
      :contact="currentContact"
      :back-url="backButtonUrl"
    />
    <!-- OUTSIDER: clicar na foto ou no nome abre os dados do contato (como no WhatsApp) -->
    <div
      v-if="!isPhone"
      class="flex items-center justify-start w-full xl:w-auto max-w-full min-w-0 xl:flex-1 cursor-pointer"
      data-header-contact
      @click="toggleContactPanel"
    >
      <BackButton
        v-if="showBackButton"
        :back-url="backButtonUrl"
        class="ltr:mr-2 rtl:ml-2"
      />
      <!-- OUTSIDER: foto com o selo do canal -->
      <ChannelAvatar
        :name="currentContact.name"
        :src="currentContact.thumbnail"
        :inbox="inbox"
        :size="40"
      />
      <div
        class="flex flex-col items-start min-w-0 ml-2 overflow-hidden rtl:ml-0 rtl:mr-2"
      >
        <div class="flex flex-row items-center max-w-full gap-1 p-0 m-0">
          <span
            class="text-sm font-medium truncate leading-tight text-n-slate-12"
          >
            {{ currentContact.name }}
          </span>
          <fluent-icon
            v-if="!isHMACVerified"
            v-tooltip="$t('CONVERSATION.UNVERIFIED_SESSION')"
            size="14"
            class="text-n-amber-10 my-0 mx-0 min-w-[14px] flex-shrink-0"
            icon="warning"
          />
        </div>

        <div
          class="flex items-center gap-1 overflow-hidden text-xs conversation--header--actions text-n-slate-11 text-ellipsis whitespace-nowrap"
        >
          <button
            type="button"
            class="truncate text-label-small text-n-slate-11 hover:text-n-slate-12 !p-0 cucursor-pointer"
            @click="copyConversationId"
          >
            {{ `#${chat.id}` }}
          </button>
          <span v-if="hasMultipleInboxes">•</span>
          <InboxName v-if="hasMultipleInboxes" :inbox="inbox" class="!mx-0" />
          <span v-if="isSnoozed">•</span>
          <span v-if="isSnoozed" class="font-medium text-n-amber-10">
            {{ snoozedDisplayText }}
          </span>
        </div>
      </div>
    </div>
    <div
      v-if="!isPhone"
      class="flex flex-row items-center justify-start xl:justify-end flex-shrink-0 gap-2 w-full xl:w-auto header-actions-wrap"
    >
      <SLACardLabel
        v-if="hasSlaPolicyId"
        :chat="chat"
        show-extended-info
        :parent-width="width"
        class="hidden md:flex"
      />
      <!-- OUTSIDER: quem está com a conversa, assumir e pedir transferência -->
      <HeaderOwnerPill :chat="currentChat" />
      <!-- OUTSIDER: busca dentro da conversa -->
      <ConversationSearchButton :conversation-id="currentChat.id" />
      <ConversationCallButton :inbox="inbox" :chat="currentChat" />
      <!-- OUTSIDER: Ligar (com confirmação) ao lado de Resolver -->
      <OutsiderHeaderCallButton :chat="currentChat" :inbox="inbox" />
      <MoreActions :conversation-id="currentChat.id" />
    </div>
  </div>
</template>
