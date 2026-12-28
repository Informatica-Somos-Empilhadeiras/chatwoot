<script setup>
// OUTSIDER (app Somos Chat): topo da conversa no celular, como o do WhatsApp: voltar, foto com o selo do canal, nome e
// "canal · quem atende"; à direita a ficha do contato, ligar e ⋮. O ⋮ abre por baixo as opções do Chatwoot que no
// computador ficam soltas no topo: quem está com a conversa (assumir, transferir), Resolver (e adiar), buscar na
// conversa, dados do contato e silenciar. Ligar pede confirmação antes (sai pelo telefone do CRM).
// As abas Mensagens e CRM continuam logo abaixo (ConversationBox.vue), no verde do topo (responsive.css).
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue';
import { useStore } from 'vuex';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import BackButton from 'dashboard/components/widgets/BackButton.vue';
import ResolveAction from 'dashboard/components/buttons/ResolveAction.vue';
import ChannelAvatar from 'dashboard/components-next/outsider/whatsappLook/ChannelAvatar.vue';
import HeaderOwnerPill from 'dashboard/components-next/outsider/whatsappLook/HeaderOwnerPill.vue';
import { useContactPanelToggle } from 'dashboard/composables/outsider/useContactPanelToggle';
import { openSearch } from 'dashboard/composables/outsider/useConversationHistory';
import { isGroupConversation } from 'dashboard/helper/outsider/groupConversations';
import { phone, dial } from '../voice/phone';
import { formatPhone } from '../voice/format';
import { onAppBack } from './nativeApp';

const props = defineProps({
  chat: { type: Object, required: true },
  inbox: { type: Object, default: null },
  contact: { type: Object, default: null },
  backUrl: { type: [String, Object], default: '' },
});

const { t } = useI18n();
const store = useStore();
const { toggleContactPanel } = useContactPanelToggle();

const sheet = ref(null); // menu | call
const number = computed(
  () => props.contact?.phone_number || props.chat?.meta?.sender?.phone_number || ''
);
const canCall = computed(
  () =>
    phone.status !== 'off' &&
    !!number.value &&
    props.inbox?.channel_type !== 'Channel::Voice' &&
    !isGroupConversation(props.chat)
);
const subtitle = computed(() =>
  [props.inbox?.name, props.chat?.meta?.assignee?.name]
    .filter(Boolean)
    .join(' · ')
);

const close = () => {
  sheet.value = null;
};
let off = null;
watch(sheet, value => {
  off?.();
  off = value ? onAppBack(close) : null;
});
onBeforeUnmount(() => off?.());
// a caixa de mensagem mostra só "Mensagem" no celular (responsive.css lê esta variável)
onMounted(() =>
  document.documentElement.style.setProperty(
    '--outsider-composer-placeholder',
    JSON.stringify(t('OUTSIDER_RESPONSIVE.CHAT.PLACEHOLDER'))
  )
);

const openContact = () => {
  close();
  toggleContactPanel();
};

const search = () => {
  close();
  openSearch();
};

const toggleMute = () => {
  close();
  if (props.chat.muted) {
    store.dispatch('unmuteConversation', props.chat.id);
    useAlert(t('CONTACT_PANEL.UNMUTED_SUCCESS'));
  } else {
    store.dispatch('muteConversation', props.chat.id);
    useAlert(t('CONTACT_PANEL.MUTED_SUCCESS'));
  }
};

const call = () => {
  close();
  const error = dial(number.value);
  if (error) useAlert(t(`OUTSIDER_VOICE.PHONE.ERRORS.${error}`));
};
</script>

<template>
  <div class="outsider-mchat-header" data-outsider-mchat-header>
    <div class="flex items-center w-full h-14 gap-1 ps-1 pe-1">
      <BackButton
        :back-url="backUrl"
        button-label=" "
        class="grid shrink-0 !text-white size-10 place-content-center [&>i]:!text-2xl [&>i]:!m-0"
      />
      <button
        type="button"
        class="flex items-center flex-1 min-w-0 gap-2.5 text-start"
        data-header-contact
        @click="openContact"
      >
        <ChannelAvatar
          :name="contact?.name || ''"
          :src="contact?.thumbnail || ''"
          :inbox="inbox"
          :size="40"
        />
        <span class="flex flex-col min-w-0">
          <span class="text-base font-semibold leading-tight text-white truncate">
            {{ contact?.name }}
          </span>
          <span class="text-xs leading-tight truncate text-white/80">
            {{ subtitle }}
          </span>
        </span>
      </button>
      <button
        type="button"
        class="grid text-white rounded-full shrink-0 size-10 place-content-center active:bg-white/15"
        :aria-label="t('OUTSIDER_RESPONSIVE.CHAT.CONTACT')"
        @click="openContact"
      >
        <span class="i-lucide-contact-round size-[22px]" />
      </button>
      <button
        v-if="canCall"
        type="button"
        class="grid text-white rounded-full shrink-0 size-10 place-content-center active:bg-white/15"
        :aria-label="t('OUTSIDER_RESPONSIVE.CHAT.CALL')"
        data-testid="outsider-mchat-call"
        @click="sheet = 'call'"
      >
        <span class="i-lucide-phone size-[22px]" />
      </button>
      <button
        type="button"
        class="grid text-white rounded-full shrink-0 size-10 place-content-center active:bg-white/15"
        :aria-label="t('CONVERSATION.HEADER.MORE_ACTIONS')"
        data-testid="outsider-mchat-menu"
        @click="sheet = 'menu'"
      >
        <span class="i-lucide-more-vertical size-[22px]" />
      </button>
    </div>

    <Teleport to="body">
      <div
        v-if="sheet"
        class="fixed inset-0 z-[60] flex items-end bg-n-black/40"
        @click.self="close"
      >
        <div
          class="w-full pt-2 rounded-t-3xl bg-n-solid-1 pb-[max(1rem,env(safe-area-inset-bottom))] max-h-[85vh] overflow-y-auto"
          data-outsider-mchat-sheet
        >
          <span class="block w-10 h-1 mx-auto mb-2 rounded-full bg-n-slate-6" />
          <template v-if="sheet === 'call'">
            <p class="px-5 mb-0 text-lg font-semibold text-n-slate-12">
              {{ t('OUTSIDER_RESPONSIVE.CHAT.CALL_TO', { name: contact?.name || '' }) }}
            </p>
            <p class="px-5 mt-1 text-sm text-n-slate-11">
              {{ formatPhone(number) }}
            </p>
            <div class="flex gap-2 px-5 mt-4">
              <button
                type="button"
                class="flex-1 h-12 text-sm font-semibold rounded-2xl bg-n-alpha-2 text-n-slate-12"
                @click="close"
              >
                {{ t('OUTSIDER_RESPONSIVE.CHAT.CANCEL') }}
              </button>
              <button
                type="button"
                class="flex items-center justify-center flex-1 h-12 gap-2 text-sm font-semibold text-white rounded-2xl bg-[#00663B]"
                data-testid="outsider-mchat-call-confirm"
                @click="call"
              >
                <span class="i-lucide-phone size-4" />
                {{ t('OUTSIDER_RESPONSIVE.CHAT.CALL') }}
              </button>
            </div>
          </template>
          <template v-else>
            <div class="flex flex-wrap items-center gap-2 px-4 pb-3 border-b border-n-weak">
              <HeaderOwnerPill :chat="chat" />
              <ResolveAction
                :conversation-id="chat.id"
                :status="chat.status"
                class="ms-auto"
              />
            </div>
            <button type="button" class="outsider-mchat-row" @click="search">
              <span class="i-lucide-search size-5" />
              {{ t('OUTSIDER_RESPONSIVE.CHAT.SEARCH') }}
            </button>
            <button type="button" class="outsider-mchat-row" @click="openContact">
              <span class="i-lucide-contact-round size-5" />
              {{ t('OUTSIDER_RESPONSIVE.CHAT.CONTACT') }}
            </button>
            <button type="button" class="outsider-mchat-row" @click="toggleMute">
              <span
                :class="chat.muted ? 'i-lucide-volume-1' : 'i-lucide-volume-off'"
                class="size-5"
              />
              {{
                chat.muted
                  ? t('OUTSIDER_RESPONSIVE.CHAT.UNMUTE')
                  : t('OUTSIDER_RESPONSIVE.CHAT.MUTE')
              }}
            </button>
          </template>
        </div>
      </div>
    </Teleport>
  </div>
</template>

<style scoped>
.outsider-mchat-header {
  width: 100%;
  background: #00663b;
  padding-top: env(safe-area-inset-top, 0);
}

.outsider-mchat-row {
  display: flex;
  width: 100%;
  align-items: center;
  gap: 1rem;
  padding: 0.95rem 1.25rem;
  font-size: 0.95rem;
  color: rgb(var(--slate-12));
  text-align: start;
}

.outsider-mchat-row > span {
  color: #00663b;
}

.outsider-mchat-row:active {
  background: rgb(var(--slate-3));
}
</style>
