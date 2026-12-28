<script setup>
// OUTSIDER: caixa de escrever da área Teams. Avisa que a mensagem sai no Teams em nome da pessoa e mostra a
// mensagem citada (responder). Enter manda; Shift+Enter quebra a linha; até 5 anexos (vão para o OneDrive ou
// para os arquivos do canal, como no Teams). "@" abre a lista de pessoas do chat ou do canal para mencionar.
// O botão de emoji abre o seletor do Chatwoot e põe o emoji onde está o cursor. O microfone grava um áudio que vai
// para o Teams como arquivo (TeamsVoiceRecorder). Na lista do "@" aparece a bolinha de presença de cada pessoa.
import { ref } from 'vue';
import { onClickOutside } from '@vueuse/core';
import { useI18n } from 'vue-i18n';
import EmojiPicker from 'shared/components/emoji/EmojiPicker.vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import TeamsVoiceRecorder from './TeamsVoiceRecorder.vue';
import PresenceDot from './PresenceDot.vue';
import TeamsLogo from './TeamsLogo.vue';
import { MAX_FILES, useTeamsComposer } from './useTeamsComposer';

const props = defineProps({
  placeholder: { type: String, default: '' },
  senderName: { type: String, default: '' },
  replyingTo: { type: Object, default: null },
  disabled: { type: Boolean, default: false },
  isSending: { type: Boolean, default: false },
  showNewPost: { type: Boolean, default: false },
  // () => Promise<[{ id, name }]>: quem dá para @mencionar (carregado no primeiro "@")
  loadMembers: { type: Function, default: null },
  // mais de 5 fotos vão em lote (evento photos)
  batches: { type: Boolean, default: false },
});

const emit = defineEmits(['send', 'cancelReply', 'photos']);

const { t } = useI18n();
const input = ref(null);
const fileInput = ref(null);
const emojiBox = ref(null);
const showEmoji = ref(false);
const recording = ref(false);
const canRecord =
  typeof window !== 'undefined' &&
  !!window.MediaRecorder &&
  !!navigator.mediaDevices?.getUserMedia;

const {
  text,
  files,
  focus,
  clear,
  insertEmoji,
  suggestions,
  mentionIndex,
  checkMention,
  closeMention,
  pickMention,
  onMentionKey,
  previewOf,
  removeFile,
  addFiles,
  onPaste,
  quoteText,
  canSend,
  send,
  onInput,
} = useTeamsComposer(props, emit, {
  input,
  loadMembers: () => props.loadMembers?.(),
});

const sendVoice = file => {
  recording.value = false;
  emit('send', { content: '', files: [file] });
};
onClickOutside(emojiBox, () => {
  showEmoji.value = false;
});

const pick = event => {
  addFiles(event.target.files);
  event.target.value = '';
};

const onKeydown = event => {
  if (onMentionKey(event)) return;
  if (event.key === 'Enter' && !event.shiftKey && !event.isComposing) {
    event.preventDefault();
    send();
  }
};

defineExpose({ focus, addFiles, clear });
</script>

<template>
  <div
    class="mx-2 md:mx-4 mb-2 md:mb-3.5 mt-2 border rounded-2xl border-n-weak bg-n-surface-1 px-3.5 py-2.5"
    data-teams-composer
  >
    <div
      v-if="replyingTo"
      class="flex items-start gap-2 px-2.5 py-1.5 mb-1.5 text-xs border-l-[3px] border-[var(--tms-accent)] rounded-md bg-n-alpha-1 text-n-slate-11"
      data-teams-quote
    >
      <Icon icon="i-lucide-reply" class="size-3.5 mt-0.5 shrink-0" />
      <span class="flex-1 min-w-0">
        <span class="block truncate">
          {{ t('OUTSIDER_TEAMS_AREA.REPLYING_TO') }}
          <b class="tms-text">
            {{
              replyingTo.mine
                ? t('OUTSIDER_TEAMS_AREA.YOU')
                : replyingTo.sender_name
            }}
          </b>
        </span>
        <span v-if="quoteText" class="block truncate">{{ quoteText }}</span>
      </span>
      <button
        type="button"
        class="text-n-slate-10 hover:text-n-slate-12"
        :title="t('OUTSIDER_TEAMS_AREA.CANCEL_REPLY')"
        @click="emit('cancelReply')"
      >
        <Icon icon="i-lucide-x" class="size-4" />
      </button>
    </div>
    <div
      v-else
      class="flex items-center gap-1.5 px-2.5 py-1 mb-1.5 text-xs rounded-lg w-max max-w-full tms-soft"
    >
      <TeamsLogo :size="13" />
      <span class="truncate">
        {{
          showNewPost
            ? t('OUTSIDER_TEAMS_AREA.NEW_POST_AS', { name: senderName })
            : t('OUTSIDER_TEAMS_AREA.SENDS_AS', { name: senderName })
        }}
      </span>
    </div>

    <div class="relative">
      <ul
        v-if="suggestions.length"
        class="absolute left-0 z-10 w-64 p-1 mb-1 overflow-hidden border shadow-lg bottom-full rounded-xl bg-n-surface-1 border-n-weak"
        data-teams-mentions
      >
        <li
          v-for="(person, index) in suggestions"
          :key="person.id"
          class="flex items-center gap-2 px-2 py-1.5 text-sm rounded-lg cursor-pointer text-n-slate-12"
          :class="index === mentionIndex ? 'tms-soft' : 'hover:bg-n-alpha-1'"
          @mousedown.prevent="pickMention(person)"
          @mouseenter="mentionIndex = index"
        >
          <span class="relative shrink-0">
            <Avatar
              :name="person.name"
              :src="person.photo || ''"
              :size="22"
              rounded-full
            />
            <PresenceDot
              :user-id="person.id"
              :size="8"
              class="absolute -right-0.5 -bottom-0.5"
            />
          </span>
          <span class="truncate">{{ person.name }}</span>
        </li>
      </ul>
      <textarea
        ref="input"
        v-model="text"
        rows="1"
        class="!m-0 !p-0 !py-1.5 !border-0 !bg-transparent !shadow-none !min-h-0 !outline-0 !rounded-none w-full text-sm text-n-slate-12 resize-none"
        :placeholder="
          disabled ? t('OUTSIDER_TEAMS_AREA.READ_ONLY') : placeholder
        "
        :disabled="disabled"
        @input="onInput"
        @keydown="onKeydown"
        @click="checkMention"
        @paste="onPaste"
        @blur="closeMention"
      />
    </div>

    <div
      v-if="files.length"
      class="flex flex-wrap gap-1.5 mb-1.5"
      data-teams-composer-files
    >
      <span
        v-for="(file, index) in files"
        :key="`${file.name}-${index}`"
        class="flex items-center gap-1.5 py-1 text-xs rounded-lg bg-n-alpha-2 text-n-slate-12"
        :class="previewOf(file) ? 'pl-1 pr-2' : 'px-2'"
      >
        <img
          v-if="previewOf(file)"
          :src="previewOf(file)"
          :alt="file.name"
          class="object-cover rounded-md size-9"
        />
        <Icon v-else icon="i-lucide-paperclip" class="size-3" />
        <span class="max-w-[160px] truncate">{{ file.name }}</span>
        <button
          type="button"
          class="grid rounded-full size-6 place-items-center hover:bg-n-alpha-2"
          :title="t('OUTSIDER_TEAMS_AREA.REMOVE_FILE')"
          @click="removeFile(index)"
        >
          <Icon icon="i-lucide-x" class="size-3" />
        </button>
      </span>
    </div>

    <TeamsVoiceRecorder
      v-if="recording"
      :sender-name="senderName"
      @send="sendVoice"
      @close="recording = false"
    />
    <div v-else class="flex items-center gap-3 text-n-slate-11">
      <button
        type="button"
        class="hover:text-n-slate-12 disabled:opacity-40"
        :disabled="disabled || (!batches && files.length >= MAX_FILES)"
        :title="t('OUTSIDER_TEAMS_AREA.ATTACH')"
        @click="fileInput?.click()"
      >
        <Icon icon="i-lucide-paperclip" class="size-5" />
      </button>
      <input
        ref="fileInput"
        type="file"
        multiple
        class="hidden"
        @change="pick"
      />
      <span ref="emojiBox" class="relative inline-flex">
        <button
          type="button"
          class="hover:text-n-slate-12 disabled:opacity-40"
          :class="showEmoji ? 'tms-text' : ''"
          :disabled="disabled"
          :title="t('OUTSIDER_TEAMS_AREA.EMOJI')"
          data-teams-emoji
          @click="showEmoji = !showEmoji"
        >
          <Icon icon="i-lucide-smile" class="size-5" />
        </button>
        <EmojiPicker
          v-if="showEmoji"
          class="left-0 mb-2 bottom-full"
          @select="insertEmoji"
        />
      </span>
      <slot name="tools" />
      <button
        v-if="canRecord"
        type="button"
        class="hover:text-n-slate-12 disabled:opacity-40"
        :disabled="disabled"
        :title="t('OUTSIDER_TEAMS_AREA.VOICE.RECORD')"
        data-teams-mic
        @click="recording = true"
      >
        <Icon icon="i-lucide-mic" class="size-5" />
      </button>
      <button
        type="button"
        class="flex items-center justify-center ml-auto rounded-full size-10 tms-accent-bg disabled:opacity-40"
        :disabled="!canSend"
        :title="t('OUTSIDER_TEAMS_AREA.SEND')"
        data-testid="teams-send"
        @click="send"
      >
        <Icon
          :icon="
            isSending ? 'i-lucide-loader-circle' : 'i-lucide-send-horizontal'
          "
          class="size-[18px]"
          :class="{ 'animate-spin': isSending }"
        />
      </button>
    </div>
  </div>
</template>
