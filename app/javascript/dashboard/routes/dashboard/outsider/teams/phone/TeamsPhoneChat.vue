<script setup>
// OUTSIDER (Teams com jeito de WhatsApp): uma conversa do Teams aberta no celular (pessoa, grupo ou canal), com a mesma
// lógica do computador (useTeamsChat) e o desenho do WhatsApp: topo verde, papel de parede, balões e a caixa arredondada
// embaixo. No canal, "3 respostas" abre a publicação sozinha com as respostas dela, e o que for escrito ali entra nela.
import {
  computed,
  nextTick,
  onBeforeUnmount,
  onMounted,
  ref,
  watch,
} from 'vue';
import { useI18n } from 'vue-i18n';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import TeamsForwardDialog from '../TeamsForwardDialog.vue';
import TeamsMentionBar from '../TeamsMentionBar.vue';
import TeamsMessageSheet from '../TeamsMessageSheet.vue';
import TeamsBatchCard from '../batches/TeamsBatchCard.vue';
import TeamsBatchPicker from '../batches/TeamsBatchPicker.vue';
import { canForward } from '../useTeamsSelection';
import { useTeamsChat } from '../useTeamsChat';
import { onAppBack } from '../../app/nativeApp';
import { openKeyboard } from '../../responsive/keyboard';
import TeamsPhoneComposer from './TeamsPhoneComposer.vue';
import TeamsPhoneHeader from './TeamsPhoneHeader.vue';
import TeamsPhoneMessage from './TeamsPhoneMessage.vue';
import { takePendingPhotos } from './pendingPhotos';
import { nameColorsInChat } from './teamColors';
import { useTeamsSearch } from './useTeamsSearch';

const props = defineProps({
  thread: { type: Object, required: true },
  canWrite: { type: Boolean, default: false },
  channelMode: { type: Boolean, default: false },
});
const emit = defineEmits(['back']);

const { t } = useI18n();
const scroller = ref(null);
const content = ref(null);
const composer = ref(null);
const {
  answer,
  batches,
  cancelSelect,
  downloadFiles,
  downloadSelected,
  filesOf,
  forwardIds,
  groupIds,
  highlight,
  isLoading,
  isLoadingOlder,
  isSelected,
  isSending,
  items,
  jumpTo,
  jumpToMention,
  loadMembers,
  loadedIds,
  loadUntil,
  more,
  olderKeepingPlace,
  onForwarded,
  onReacted,
  onRowClick,
  onSend,
  onSendPhotos,
  openForward,
  openPost,
  photosToSend,
  postOf,
  press,
  quoteTitle,
  quoteTo,
  replies,
  retry,
  rows,
  seen,
  seenNames,
  selected,
  selectedFiles,
  selecting,
  senderName,
  sheetFor,
  sheetRow,
  showNames,
  startSelect,
  targetName,
  ticksOf,
  zipping,
} = useTeamsChat(props, { scroller, composer });

const {
  isSearching,
  isLooking,
  query,
  matches,
  position,
  goNewer,
  goOlder,
  openSearch,
  closeSearch,
} = useTeamsSearch({ items, loadUntil, highlight });
const colorOf = nameColorsInChat();
const searchInput = ref(null);
const startSearch = () => {
  openPost.value = null;
  openSearch();
  nextTick(() => openKeyboard(searchInput.value));
};

// ---------- a publicação aberta com as respostas ----------
const post = computed(() => (openPost.value ? postOf(openPost.value) : null));
const closePost = () => {
  openPost.value = null;
};
const repliesOf = message =>
  openPost.value || !message.graph_id ? null : replies.value[message.graph_id];
const placeholder = computed(() =>
  openPost.value
    ? t('OUTSIDER_TEAMS_AREA.PHONE.REPLY')
    : t('OUTSIDER_TEAMS_AREA.PHONE.MESSAGE')
);

// ---------- fica no fim quando já estava no fim (teclado abriu, foto terminou de carregar, chegou mensagem) ----------
const isAway = ref(false);
let isAtEnd = true;
const onScroll = () => {
  const el = scroller.value;
  if (!el) return;
  const distance = el.scrollHeight - el.scrollTop - el.clientHeight;
  isAtEnd = distance < 80;
  isAway.value = distance > 500;
};
const toEnd = () => {
  const el = scroller.value;
  if (el) el.scrollTop = el.scrollHeight;
};
let sizes = null;
onMounted(() => {
  sizes = new ResizeObserver(() => isAtEnd && toEnd());
  sizes.observe(scroller.value);
  sizes.observe(content.value);
  // foto tirada pela câmera da lista
  const photos = takePendingPhotos();
  if (photos.length) photosToSend.value = { files: photos, text: '' };
});

// ---------- voltar do celular: fecha o que estiver por cima antes de sair da conversa ----------
const layer = computed(() => {
  if (sheetFor.value)
    return () => {
      sheetFor.value = null;
    };
  if (forwardIds.value)
    return () => {
      forwardIds.value = null;
    };
  if (selecting.value) return cancelSelect;
  if (isSearching.value) return closeSearch;
  return openPost.value ? closePost : null;
});
let stopBack = null;
watch(layer, close => {
  stopBack?.();
  stopBack = close ? onAppBack(close) : null;
});
onBeforeUnmount(() => {
  stopBack?.();
  sizes?.disconnect();
});
const back = () => (openPost.value ? closePost() : emit('back'));

const dayText = row => row.title || row.full;
</script>

<template>
  <div class="relative flex flex-col flex-1 min-w-0 tms-bg">
    <!-- selecionar: as ações no topo, como no WhatsApp -->
    <header
      v-if="selecting"
      class="flex items-center text-white shrink-0 tms-phone-top tms-phone-bar"
      data-teams-selection-bar
    >
      <button
        type="button"
        class="tms-phone-icon"
        :aria-label="t('OUTSIDER_TEAMS_AREA.SELECT.CANCEL')"
        @click="cancelSelect"
      >
        <Icon icon="i-lucide-x" class="size-6" />
      </button>
      <span class="flex-1 text-lg font-semibold ms-1">
        {{ selected.length }}
      </span>
      <button
        type="button"
        class="tms-phone-icon disabled:opacity-40"
        :disabled="!selectedFiles.length || zipping"
        :aria-label="t('OUTSIDER_TEAMS_AREA.SHEET.DOWNLOAD')"
        data-teams-selection-download
        @click="downloadSelected"
      >
        <Icon
          :icon="zipping ? 'i-lucide-loader-circle' : 'i-lucide-download'"
          class="size-6"
          :class="{ 'animate-spin': zipping }"
        />
      </button>
      <button
        type="button"
        class="tms-phone-icon disabled:opacity-40"
        :disabled="!selected.length"
        :aria-label="t('OUTSIDER_TEAMS_AREA.FORWARD.BUTTON')"
        data-teams-selection-forward
        @click="openForward(selected)"
      >
        <Icon icon="i-lucide-forward" class="size-6" />
      </button>
    </header>
    <!-- procurar na conversa -->
    <header
      v-else-if="isSearching"
      class="flex items-center gap-1 text-white shrink-0 tms-phone-top tms-phone-bar"
      data-testid="teams-phone-chat-search"
    >
      <button
        type="button"
        class="tms-phone-icon"
        :aria-label="t('OUTSIDER_TEAMS_AREA.BACK')"
        @click="closeSearch"
      >
        <Icon icon="i-lucide-arrow-left" class="size-6" />
      </button>
      <input
        ref="searchInput"
        v-model="query"
        type="search"
        enterkeyhint="search"
        class="flex-1 min-w-0 !m-0 !px-4 !h-10 !border-0 !rounded-full !bg-white/15 !text-base !text-white placeholder:!text-white/70 !outline-none !shadow-none"
        :placeholder="t('OUTSIDER_TEAMS_AREA.PHONE.FIND')"
        @keydown.enter="goOlder"
      />
      <span class="text-xs text-center min-w-9 text-white/80">
        <Spinner v-if="isLooking" :size="14" />
        <template v-else-if="query.trim().length > 1">
          {{ `${position + 1}/${matches.length}` }}
        </template>
      </span>
      <button
        type="button"
        class="tms-phone-icon !w-9 disabled:opacity-40"
        :disabled="query.trim().length < 2 || isLooking"
        :aria-label="t('OUTSIDER_TEAMS_AREA.PHONE.FIND_OLDER')"
        @click="goOlder"
      >
        <Icon icon="i-lucide-chevron-up" class="size-6" />
      </button>
      <button
        type="button"
        class="tms-phone-icon !w-9 disabled:opacity-40"
        :disabled="position < 1"
        :aria-label="t('OUTSIDER_TEAMS_AREA.PHONE.FIND_NEWER')"
        @click="goNewer"
      >
        <Icon icon="i-lucide-chevron-down" class="size-6" />
      </button>
    </header>
    <TeamsPhoneHeader
      v-else
      :thread="thread"
      :title="openPost ? t('OUTSIDER_TEAMS_AREA.PHONE.REPLIES_TITLE') : ''"
      :hint="openPost ? `# ${thread.title}` : ''"
      @back="back"
      @search="startSearch"
      @select="startSelect()"
    />

    <TeamsMentionBar
      v-if="!openPost"
      :thread="thread"
      :loaded-ids="loadedIds"
      @jump="jumpToMention"
    />

    <div
      ref="scroller"
      class="flex-1 min-h-0 overflow-y-auto overscroll-contain"
      data-teams-scroller
      @scroll.passive="onScroll"
    >
      <div ref="content" class="flex flex-col px-2 py-2.5">
        <div v-if="isLoading" class="flex justify-center py-10">
          <Spinner :size="20" />
        </div>
        <button
          v-else-if="more && !post"
          type="button"
          class="self-center tms-chip !text-n-slate-12"
          :disabled="isLoadingOlder"
          @click="olderKeepingPlace"
        >
          <Spinner v-if="isLoadingOlder" :size="12" />
          {{ t('OUTSIDER_TEAMS_AREA.LOAD_OLDER') }}
        </button>
        <p
          v-if="!isLoading && !items.length && !batches.cards.value.length"
          class="self-center mt-8 mb-0 tms-chip"
        >
          {{
            channelMode
              ? t('OUTSIDER_TEAMS_AREA.NO_POSTS')
              : t('OUTSIDER_TEAMS_AREA.NO_MESSAGES')
          }}
        </p>

        <template v-for="row in rows" :key="row.key">
          <span v-if="row.type === 'day'" class="self-center tms-chip">
            {{ dayText(row) }}
          </span>
          <span
            v-else-if="row.type === 'new'"
            class="self-center font-semibold tms-chip tms-text"
            data-teams-new
          >
            {{ t('OUTSIDER_TEAMS_AREA.NEW_MESSAGES') }}
          </span>
          <div
            v-else
            class="tms-line-box"
            :class="{ 'is-selected': selecting && isSelected(row) }"
            :data-teams-ids="row.group.map(message => message.id).join(' ')"
            :data-teams-message="row.message.id"
            v-on="press.handlers(row.key)"
            @click.capture="press.swallowClick($event), onRowClick($event, row)"
          >
            <span
              v-if="selecting"
              class="tms-line-box__check"
              :class="{
                'is-on': isSelected(row),
                'opacity-40': !groupIds(row).length,
              }"
            >
              <span v-if="isSelected(row)" class="i-lucide-check size-3" />
            </span>
            <TeamsPhoneMessage
              :row="row"
              :can-write="canWrite"
              :show-names="showNames"
              :color-of="colorOf"
              :quote-title="quoteTitle"
              :ticks="ticksOf(row)"
              :seen-names="seenNames(row)"
              :sent-in-batch="batches.doneIds.value.has(row.message.id)"
              :replies="repliesOf(row.message)"
              @jump="jumpTo"
              @open-post="openPost = $event"
              @retry="retry"
              @reacted="onReacted"
            />
          </div>
        </template>
        <TeamsBatchCard
          v-for="batch in batches.cards.value"
          :key="batch.key"
          :batch="batch"
          @retry="batches.resend(batch)"
          @send-arrived="batches.sendArrived(batch)"
          @discard="batches.discard(batch)"
        />
      </div>
    </div>
    <div class="relative">
      <button
        v-if="isAway"
        type="button"
        class="tms-to-end"
        :aria-label="t('OUTSIDER_TEAMS_AREA.PHONE.TO_END')"
        @click="toEnd"
      >
        <Icon icon="i-lucide-chevrons-down" class="size-5" />
      </button>
    </div>

    <TeamsPhoneComposer
      v-show="!selecting"
      ref="composer"
      :sender-name="senderName"
      :replying-to="quoteTo"
      :placeholder="placeholder"
      :disabled="!canWrite"
      :is-sending="isSending"
      :load-members="loadMembers"
      @cancel-reply="quoteTo = null"
      @send="onSend"
      @photos="photosToSend = $event"
    />

    <TeamsMessageSheet
      v-if="sheetRow"
      :message="sheetRow.message"
      :can-write="canWrite"
      :can-forward="canForward(sheetRow.message)"
      :can-download="filesOf(sheetRow.group).length > 0"
      :seen="seen.active ? seen.detailsOf(sheetRow.message) : null"
      @close="sheetFor = null"
      @reply="answer(sheetRow.message)"
      @forward="openForward(groupIds(sheetRow))"
      @download="downloadFiles(filesOf(sheetRow.group))"
      @select="startSelect(sheetRow)"
      @reacted="onReacted"
    />
    <TeamsForwardDialog
      v-if="forwardIds"
      :thread-id="thread.id"
      :message-ids="forwardIds"
      @close="forwardIds = null"
      @done="onForwarded"
    />
    <TeamsBatchPicker
      v-if="photosToSend"
      :files="photosToSend.files"
      :text="photosToSend.text"
      :target="targetName"
      :folders="batches.folders.value"
      @close="photosToSend = null"
      @send="onSendPhotos"
    />
  </div>
</template>
