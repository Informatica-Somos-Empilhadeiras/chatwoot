<script setup>
// OUTSIDER (Teams com jeito de WhatsApp): a caixa de escrever do celular: emoji, "Mensagem", clipe (fotos e vídeos ou
// documento), câmera e, à direita, o botão redondo: microfone com a caixa vazia, enviar quando há o que mandar. Fotos da
// galeria e da câmera abrem a grade de escolha (batches/). O teclado só abre quando a pessoa toca no campo: escolher um
// emoji, responder ou anexar não abre. Enter quebra a linha, como no WhatsApp.
import { nextTick, ref, watch } from 'vue';
import { onClickOutside } from '@vueuse/core';
import { useI18n } from 'vue-i18n';
import EmojiPicker from 'shared/components/emoji/EmojiPicker.vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import TeamsVoiceRecorder from '../TeamsVoiceRecorder.vue';
import { useTeamsComposer } from '../useTeamsComposer';
import { onAppBack } from '../../app/nativeApp';

const props = defineProps({
  placeholder: { type: String, default: '' },
  senderName: { type: String, default: '' },
  replyingTo: { type: Object, default: null },
  disabled: { type: Boolean, default: false },
  isSending: { type: Boolean, default: false },
  loadMembers: { type: Function, default: null },
  batches: { type: Boolean, default: true },
});
const emit = defineEmits(['send', 'cancelReply', 'photos']);

const { t } = useI18n();
const input = ref(null);
const galleryInput = ref(null);
const cameraInput = ref(null);
const documentInput = ref(null);
const panelBox = ref(null);
// 'emoji' | 'attach' | null
const panel = ref(null);
const isPanelReady = ref(false);
const recording = ref(false);
const canRecord =
  !!window.MediaRecorder && !!navigator.mediaDevices?.getUserMedia;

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
  previewOf,
  removeFile,
  addFiles,
  sendInBatch,
  onPaste,
  quoteText,
  canSend,
  send,
  onInput,
} = useTeamsComposer(props, emit, {
  input,
  loadMembers: () => props.loadMembers?.(),
});

const closePanel = () => {
  panel.value = null;
};
// a busca do seletor de emoji pega o foco quando abre, e o teclado subiria: a parte fica inerte até terminar de montar
const toggle = async name => {
  isPanelReady.value = false;
  panel.value = panel.value === name ? null : name;
  await nextTick();
  isPanelReady.value = true;
};
onClickOutside(panelBox, closePanel);
let stopBack = null;
watch(panel, open => {
  stopBack?.();
  stopBack = open ? onAppBack(closePanel) : null;
});

const pickPhotos = event => {
  const list = Array.from(event.target.files || []);
  event.target.value = '';
  if (list.length) sendInBatch(list);
};
const pickDocuments = event => {
  addFiles(event.target.files);
  event.target.value = '';
};
const choose = field => {
  closePanel();
  field?.click();
};

const sendVoice = file => {
  recording.value = false;
  emit('send', { content: '', files: [file] });
};

defineExpose({ focus, addFiles, clear });
</script>

<template>
  <div class="relative shrink-0 tms-phone-composer" data-teams-composer>
    <ul
      v-if="suggestions.length"
      class="absolute z-10 p-1 mb-1 border shadow-lg inset-x-2 bottom-full rounded-2xl bg-n-solid-1 border-n-weak"
      data-teams-mentions
    >
      <li
        v-for="(person, index) in suggestions"
        :key="person.id"
        class="flex items-center gap-3 px-3 text-base rounded-xl min-h-12 text-n-slate-12"
        :class="{ 'tms-soft': index === mentionIndex }"
        @pointerdown.prevent
        @click="pickMention(person)"
      >
        <Avatar
          :name="person.name"
          :src="person.photo || ''"
          :size="32"
          rounded-full
        />
        <span class="truncate">{{ person.name }}</span>
      </li>
    </ul>

    <TeamsVoiceRecorder
      v-if="recording"
      class="!bg-n-solid-1 !border-0 min-h-12 shadow-sm"
      :sender-name="senderName"
      @send="sendVoice"
      @close="recording = false"
    />
    <template v-else>
      <div class="tms-phone-pill">
        <div
          v-if="replyingTo"
          class="flex items-start gap-1 m-1.5 mb-0"
          data-teams-quote
        >
          <span class="flex-1 tms-quote !m-0">
            <b class="block truncate tms-text">
              {{
                replyingTo.mine
                  ? t('OUTSIDER_TEAMS_AREA.YOU')
                  : replyingTo.sender_name
              }}
            </b>
            <span class="truncate">{{ quoteText }}</span>
          </span>
          <button
            type="button"
            class="grid size-9 place-items-center text-n-slate-11"
            :aria-label="t('OUTSIDER_TEAMS_AREA.CANCEL_REPLY')"
            @click="emit('cancelReply')"
          >
            <Icon icon="i-lucide-x" class="size-5" />
          </button>
        </div>
        <div
          v-if="files.length"
          class="flex flex-wrap gap-1.5 p-2 pb-0"
          data-teams-composer-files
        >
          <span
            v-for="(file, index) in files"
            :key="`${file.name}-${index}`"
            class="flex items-center gap-1.5 py-1 px-2 text-sm rounded-xl bg-n-alpha-2 text-n-slate-12"
          >
            <img
              v-if="previewOf(file)"
              :src="previewOf(file)"
              :alt="file.name"
              class="object-cover rounded-md size-9"
            />
            <Icon v-else icon="i-lucide-file" class="size-4" />
            <span class="max-w-[10rem] truncate">{{ file.name }}</span>
            <button
              type="button"
              class="grid rounded-full size-8 place-items-center"
              :aria-label="t('OUTSIDER_TEAMS_AREA.REMOVE_FILE')"
              @click="removeFile(index)"
            >
              <Icon icon="i-lucide-x" class="size-4" />
            </button>
          </span>
        </div>
        <div class="tms-phone-pill__row">
          <button
            type="button"
            class="tms-phone-pill__icon"
            :disabled="disabled"
            :aria-label="t('OUTSIDER_TEAMS_AREA.EMOJI')"
            data-teams-emoji
            @pointerdown.stop
            @click="toggle('emoji')"
          >
            <Icon icon="i-lucide-smile" class="size-6" />
          </button>
          <textarea
            ref="input"
            v-model="text"
            rows="1"
            class="flex-1 min-w-0 !m-0 !px-0 !py-3 !border-0 !bg-transparent !shadow-none !min-h-12 !outline-0 !rounded-none !text-base !leading-6 text-n-slate-12 resize-none"
            :placeholder="
              disabled ? t('OUTSIDER_TEAMS_AREA.READ_ONLY') : placeholder
            "
            :disabled="disabled"
            data-teams-field
            @input="onInput"
            @click="checkMention"
            @paste="onPaste"
            @blur="closeMention"
          />
          <button
            type="button"
            class="tms-phone-pill__icon"
            :disabled="disabled"
            :aria-label="t('OUTSIDER_TEAMS_AREA.PHONE.ATTACH')"
            data-teams-attach
            @pointerdown.stop
            @click="toggle('attach')"
          >
            <Icon icon="i-lucide-paperclip" class="size-[22px]" />
          </button>
          <button
            v-if="!text && !files.length"
            type="button"
            class="tms-phone-pill__icon me-1"
            :disabled="disabled"
            :aria-label="t('OUTSIDER_TEAMS_AREA.PHONE.CAMERA')"
            data-teams-camera
            @click="cameraInput?.click()"
          >
            <Icon icon="i-lucide-camera" class="size-6" />
          </button>
        </div>
      </div>
      <button
        v-if="canSend || isSending || !canRecord"
        type="button"
        class="tms-phone-send"
        :disabled="!canSend"
        :aria-label="t('OUTSIDER_TEAMS_AREA.SEND')"
        data-testid="teams-send"
        @pointerdown.prevent
        @click="send"
      >
        <Icon
          :icon="isSending ? 'i-lucide-loader-circle' : 'i-lucide-send'"
          class="size-6"
          :class="{ 'animate-spin': isSending }"
        />
      </button>
      <button
        v-else
        type="button"
        class="tms-phone-send"
        :disabled="disabled"
        :aria-label="t('OUTSIDER_TEAMS_AREA.VOICE.RECORD')"
        data-teams-mic
        @click="recording = true"
      >
        <Icon icon="i-lucide-mic" class="size-6" />
      </button>
    </template>

    <div
      v-if="panel"
      ref="panelBox"
      class="absolute z-20 mb-1 inset-x-2 bottom-full"
      :inert="!isPanelReady"
      :data-teams-panel="panel"
    >
      <EmojiPicker
        v-if="panel === 'emoji'"
        class="!static !w-full"
        @select="insertEmoji"
      />
      <ul v-else class="tms-phone-attach">
        <li>
          <button type="button" @click="choose(galleryInput)">
            <span class="bg-[#1d6ff2]">
              <Icon icon="i-lucide-images" class="size-6" />
            </span>
            {{ t('OUTSIDER_TEAMS_AREA.PHONE.GALLERY') }}
          </button>
        </li>
        <li>
          <button type="button" @click="choose(cameraInput)">
            <span class="bg-[#d92d6b]">
              <Icon icon="i-lucide-camera" class="size-6" />
            </span>
            {{ t('OUTSIDER_TEAMS_AREA.PHONE.CAMERA') }}
          </button>
        </li>
        <li>
          <button type="button" @click="choose(documentInput)">
            <span class="bg-[#6d28d9]">
              <Icon icon="i-lucide-file-text" class="size-6" />
            </span>
            {{ t('OUTSIDER_TEAMS_AREA.PHONE.DOCUMENT') }}
          </button>
        </li>
      </ul>
    </div>

    <input
      ref="galleryInput"
      type="file"
      multiple
      accept="image/*,video/*"
      class="hidden"
      data-teams-gallery-input
      @change="pickPhotos"
    />
    <input
      ref="cameraInput"
      type="file"
      accept="image/*"
      capture="environment"
      class="hidden"
      @change="pickPhotos"
    />
    <input
      ref="documentInput"
      type="file"
      multiple
      class="hidden"
      @change="pickDocuments"
    />
  </div>
</template>
