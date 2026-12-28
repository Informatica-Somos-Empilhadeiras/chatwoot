<script setup>
// OUTSIDER: um chat do Teams aberto (1:1, grupo ou chat de reunião) e também o canal no modo Conversa (channelMode):
// tudo em sequência, como no WhatsApp. Balões no roxo do Teams para as mensagens da própria pessoa; nos grupos e no
// canal, o nome de quem escreveu em cima. Separador por dia e "Mensagens novas" desde a última leitura.
// Responder (passar o mouse no balão) cita a mensagem: no chat sai como "responder citando" do Teams; no canal a
// resposta entra na publicação e a citação aparece aqui. "@você" marca quem chamou a pessoa.
// Reações (👍 ❤️ ...) embaixo do balão e botão de reagir; barra de menções no topo para ir de uma citação à outra
// (busca as mensagens mais antigas se a citação ainda não estiver na tela).
// Fotos/vídeos mandados em sequência pela mesma pessoa viram um álbum só (teamsMedia.js), e o visualizador abre com
// todas as fotos/vídeos do chat. "Selecionar" (ou o botão de encaminhar no balão) marca mensagens para encaminhar a
// outros chats/canais (TeamsForwardDialog.vue) ou baixar os arquivos delas num .zip.
// Os ✓ dentro do balão da própria pessoa: ✓✓ azul quando viram (useTeamsSeen). Mais de 5 fotos de uma vez abrem a grade de
// escolha e vão em lote (batches/). O que a conversa faz fica em useTeamsChat; no celular quem desenha é o TeamsPhoneChat.
import { ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import TeamsThreadHeader from './TeamsThreadHeader.vue';
import TeamsComposer from './TeamsComposer.vue';
import TeamsDropOverlay from './TeamsDropOverlay.vue';
import TeamsMessageSheet from './TeamsMessageSheet.vue';
import TeamsAttachments from './TeamsAttachments.vue';
import TeamsText from './TeamsText.vue';
import TeamsReactions from './TeamsReactions.vue';
import TeamsMentionBar from './TeamsMentionBar.vue';
import TeamsForwardDialog from './TeamsForwardDialog.vue';
import TeamsTicks from './TeamsTicks.vue';
import TeamsBatchCard from './batches/TeamsBatchCard.vue';
import TeamsBatchPicker from './batches/TeamsBatchPicker.vue';
import { canForward } from './useTeamsSelection';
import { useTeamsChat } from './useTeamsChat';
import { timeOf } from './helpers';

const props = defineProps({
  thread: { type: Object, required: true },
  canWrite: { type: Boolean, default: false },
  channelMode: { type: Boolean, default: false },
});
const emit = defineEmits(['back', 'changeView']);

const { t } = useI18n();
const scroller = ref(null);
const composer = ref(null);
const {
  answer,
  batches,
  cancelSelect,
  downloadFiles,
  downloadSelected,
  dragging,
  dropHandlers,
  filesOf,
  forwardIds,
  groupIds,
  isLoading,
  isLoadingOlder,
  isSelected,
  isSending,
  items,
  jumpTo,
  jumpToMention,
  loadMembers,
  loadedIds,
  more,
  olderKeepingPlace,
  onForwarded,
  onReacted,
  onRowClick,
  onSend,
  onSendPhotos,
  openForward,
  photosToSend,
  placeholder,
  press,
  quoteTitle,
  quoteTo,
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
</script>

<template>
  <div class="relative flex flex-col flex-1 min-w-0" v-on="dropHandlers">
    <TeamsDropOverlay v-if="dragging" />
    <TeamsThreadHeader
      :thread="thread"
      :view-mode="channelMode ? 'conversa' : 'publicacoes'"
      @back="emit('back')"
      @change-view="mode => emit('changeView', mode)"
    />
    <TeamsMentionBar
      :thread="thread"
      :loaded-ids="loadedIds"
      @jump="jumpToMention"
    />
    <div
      ref="scroller"
      class="flex flex-col flex-1 min-h-0 gap-1.5 px-4 py-4 overflow-y-auto md:px-8 tms-bg"
    >
      <div v-if="isLoading" class="flex justify-center py-10">
        <Spinner :size="20" />
      </div>
      <button
        v-else-if="more"
        type="button"
        class="self-center px-3 py-1 mb-2 text-xs border rounded-full bg-n-surface-1 text-n-slate-11 border-n-weak"
        :disabled="isLoadingOlder"
        @click="olderKeepingPlace"
      >
        {{ t('OUTSIDER_TEAMS_AREA.LOAD_OLDER') }}
      </button>
      <p
        v-if="!isLoading && !items.length"
        class="py-10 mb-0 text-sm text-center text-n-slate-11"
      >
        {{
          channelMode
            ? t('OUTSIDER_TEAMS_AREA.NO_POSTS')
            : t('OUTSIDER_TEAMS_AREA.NO_MESSAGES')
        }}
      </p>

      <template v-for="row in rows" :key="row.key">
        <div
          v-if="row.type === 'day'"
          class="flex items-center self-center gap-2 px-3.5 py-1 my-2 text-xs border rounded-full bg-n-surface-1 border-n-weak text-n-slate-11"
        >
          <Icon icon="i-lucide-calendar" class="size-3.5" />
          <b v-if="row.title" class="text-n-slate-12">{{ row.title }}</b>
          {{ row.full }}
        </div>
        <div
          v-else-if="row.type === 'new'"
          class="flex items-center gap-3 my-2 text-xs font-semibold tms-text"
          data-teams-new
        >
          <span class="flex-1 h-px tms-accent-bg" />
          {{ t('OUTSIDER_TEAMS_AREA.NEW_MESSAGES') }}
          <span class="flex-1 h-px tms-accent-bg" />
        </div>
        <div
          v-else
          class="relative flex flex-col w-full transition-colors rounded-lg"
          :class="[
            selecting ? 'ltr:pl-9 rtl:pr-9 cursor-pointer' : '',
            selecting && isSelected(row) ? 'bg-n-alpha-2' : '',
          ]"
          :data-teams-ids="row.group.map(message => message.id).join(' ')"
          @click.capture="onRowClick($event, row)"
        >
          <span
            v-if="selecting"
            class="absolute grid -translate-y-1/2 border-2 rounded-full top-1/2 ltr:left-2 rtl:right-2 size-5 place-items-center"
            :class="
              isSelected(row)
                ? 'tms-accent-bg border-transparent text-white'
                : groupIds(row).length
                  ? 'border-n-slate-8 bg-n-surface-1'
                  : 'border-n-slate-6 opacity-40'
            "
            data-teams-select-box
          >
            <span v-if="isSelected(row)" class="i-lucide-check size-3" />
          </span>
          <div
            class="flex gap-2.5 max-w-[85%] md:max-w-[70%] group select-none md:select-auto [-webkit-touch-callout:none]"
            :class="[
              row.message.mine ? 'self-end flex-row-reverse' : '',
              row.first ? 'mt-2' : '',
            ]"
            :data-teams-message="row.message.id"
            v-on="press.handlers(row.key)"
            @click.capture="press.swallowClick"
          >
            <span v-if="!row.message.mine" class="w-[30px] shrink-0">
              <Avatar
                v-if="row.first"
                :name="row.message.sender_name || '?'"
                :src="row.message.sender_photo || ''"
                :size="30"
                rounded-full
              />
            </span>
            <div class="min-w-0">
              <div
                v-if="row.first"
                class="mb-0.5 text-xs text-n-slate-11"
                :class="row.message.mine ? 'text-right' : ''"
              >
                <b
                  v-if="!row.message.mine && showNames"
                  class="mr-1.5 font-semibold text-n-slate-12"
                >
                  {{ row.message.sender_name }}
                </b>
                {{ timeOf(row.message.sent_at) }}
              </div>
              <div
                class="flex items-center gap-1"
                :class="row.message.mine ? 'flex-row-reverse' : ''"
              >
                <div
                  class="px-3.5 py-2 text-sm leading-relaxed shadow-sm break-words whitespace-pre-wrap min-w-0"
                  :class="[
                    row.message.mine
                      ? 'tms-mine text-n-slate-12 rounded-[14px] rounded-tr-md'
                      : 'bg-n-surface-1 text-n-slate-12 rounded-[14px] rounded-tl-md',
                    row.message.mentions_me ? 'tms-mention' : '',
                  ]"
                >
                  <span
                    v-if="row.message.mentions_me"
                    class="flex items-center gap-1 px-1.5 mb-1 text-[11px] font-semibold rounded-md w-max tms-soft"
                  >
                    {{ '@' }} {{ t('OUTSIDER_TEAMS_AREA.MENTIONED_YOU') }}
                  </span>
                  <button
                    v-if="row.quote"
                    type="button"
                    class="block w-full px-2.5 py-1.5 mb-1.5 text-xs whitespace-normal rounded-lg !border-0 !border-l-[3px] !border-solid !border-[var(--tms-accent)] bg-n-alpha-1 text-start"
                    @click="jumpTo(row.quote)"
                  >
                    <b class="block tms-text">{{ quoteTitle(row.quote) }}</b>
                    <span class="line-clamp-2 text-n-slate-11">
                      {{ row.quote.text }}
                    </span>
                  </button>
                  <i v-if="row.message.deleted" class="text-n-slate-10">
                    {{ t('OUTSIDER_TEAMS_AREA.DELETED') }}
                  </i>
                  <template v-else>
                    <b
                      v-if="channelMode && row.message.subject"
                      class="block mb-0.5 text-[15px]"
                    >
                      {{ row.message.subject }}
                    </b>
                    <TeamsText
                      v-if="row.message.content"
                      :text="row.message.content"
                    />
                    <TeamsAttachments
                      :message="row.message"
                      :group="row.group.length > 1 ? row.group : null"
                      :sent-in-batch="batches.doneIds.value.has(row.message.id)"
                    />
                  </template>
                  <span
                    v-if="row.message.edited_at && !row.message.deleted"
                    class="ml-1 text-[11px] text-n-slate-10"
                  >
                    {{ t('OUTSIDER_TEAMS_AREA.EDITED') }}
                  </span>
                  <TeamsTicks
                    v-if="
                      row.message.mine &&
                      row.message.status === 'sent' &&
                      seen.active &&
                      !row.message.deleted
                    "
                    class="float-right mt-1.5 -mb-0.5 ltr:ml-2 rtl:mr-2"
                    :state="ticksOf(row)"
                    :names="seenNames(row)"
                  />
                </div>
                <button
                  v-if="
                    canWrite && row.message.graph_id && !row.message.deleted
                  "
                  type="button"
                  class="grid transition-opacity rounded-full opacity-0 size-7 place-items-center shrink-0 text-n-slate-11 hover:bg-n-alpha-2 group-hover:opacity-100 focus:opacity-100 [@media(hover:none)]:hidden"
                  :title="t('OUTSIDER_TEAMS_AREA.REPLY')"
                  data-teams-reply
                  @click="answer(row.message)"
                >
                  <Icon icon="i-lucide-reply" class="size-4" />
                </button>
                <button
                  v-if="!selecting && canForward(row.message)"
                  type="button"
                  class="grid transition-opacity rounded-full opacity-0 size-7 place-items-center shrink-0 text-n-slate-11 hover:bg-n-alpha-2 group-hover:opacity-100 focus:opacity-100 [@media(hover:none)]:hidden"
                  :title="t('OUTSIDER_TEAMS_AREA.FORWARD.BUTTON')"
                  data-teams-forward-one
                  @click="openForward(groupIds(row))"
                >
                  <Icon icon="i-lucide-forward" class="size-4" />
                </button>
                <button
                  v-if="!selecting && canForward(row.message)"
                  type="button"
                  class="grid transition-opacity rounded-full opacity-0 size-7 place-items-center shrink-0 text-n-slate-11 hover:bg-n-alpha-2 group-hover:opacity-100 focus:opacity-100 [@media(hover:none)]:hidden"
                  :title="t('OUTSIDER_TEAMS_AREA.SELECT.BUTTON')"
                  data-teams-select
                  @click="startSelect(row)"
                >
                  <Icon icon="i-lucide-list-checks" class="size-4" />
                </button>
                <TeamsReactions
                  class="[@media(hover:none)]:hidden"
                  :message="row.message"
                  :can-react="canWrite"
                  :align-end="row.message.mine"
                  only="button"
                  @updated="onReacted"
                />
              </div>
              <TeamsReactions
                :message="row.message"
                :can-react="canWrite"
                :align-end="row.message.mine"
                only="chips"
                @updated="onReacted"
              />
              <div
                v-if="row.message.status !== 'sent'"
                class="flex items-center justify-end gap-1 mt-0.5 text-[11px]"
                :class="
                  row.message.status === 'failed'
                    ? 'text-n-ruby-11'
                    : 'text-n-slate-10'
                "
              >
                <template v-if="row.message.status === 'sending'">
                  <Icon icon="i-lucide-clock" class="size-3" />
                  {{ t('OUTSIDER_TEAMS_AREA.SENDING') }}
                </template>
                <template v-else>
                  <Icon icon="i-lucide-circle-alert" class="size-3" />
                  {{ t('OUTSIDER_TEAMS_AREA.FAILED') }}
                  <button
                    type="button"
                    class="ml-1 font-semibold underline"
                    :title="row.message.error"
                    @click="retry(row.message)"
                  >
                    {{ t('OUTSIDER_TEAMS_AREA.RETRY') }}
                  </button>
                </template>
              </div>
            </div>
          </div>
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
    <!-- modo seleção: no lugar da caixa de escrever -->
    <div
      v-if="selecting"
      class="flex flex-wrap items-center gap-2 px-4 py-3 border-t border-n-weak bg-n-surface-1"
      data-teams-selection-bar
    >
      <button
        type="button"
        class="grid rounded-full size-8 place-items-center text-n-slate-11 hover:bg-n-alpha-2"
        :title="t('OUTSIDER_TEAMS_AREA.SELECT.CANCEL')"
        @click="cancelSelect"
      >
        <Icon icon="i-lucide-x" class="size-4" />
      </button>
      <span class="flex-1 text-sm font-medium text-n-slate-12">
        {{
          t(
            'OUTSIDER_TEAMS_AREA.SELECT.COUNT',
            { count: selected.length },
            selected.length
          )
        }}
      </span>
      <button
        type="button"
        class="flex items-center gap-1.5 h-9 px-3 text-sm rounded-lg border border-n-weak text-n-slate-12 hover:bg-n-alpha-1 disabled:opacity-50"
        :disabled="!selectedFiles.length || zipping"
        data-teams-selection-download
        @click="downloadSelected"
      >
        <Icon
          :icon="zipping ? 'i-lucide-loader-circle' : 'i-lucide-download'"
          class="size-4"
          :class="{ 'animate-spin': zipping }"
        />
        {{
          t(
            'OUTSIDER_TEAMS_AREA.SELECT.DOWNLOAD',
            { count: selectedFiles.length },
            selectedFiles.length
          )
        }}
      </button>
      <button
        type="button"
        class="flex items-center gap-1.5 h-9 px-3 text-sm font-semibold rounded-lg tms-accent-bg disabled:opacity-50"
        :disabled="!selected.length"
        data-teams-selection-forward
        @click="openForward(selected)"
      >
        <Icon icon="i-lucide-forward" class="size-4" />
        {{ t('OUTSIDER_TEAMS_AREA.FORWARD.BUTTON') }}
      </button>
    </div>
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
    <TeamsComposer
      v-show="!selecting"
      ref="composer"
      :sender-name="senderName"
      batches
      :replying-to="quoteTo"
      :placeholder="placeholder"
      :disabled="!canWrite"
      :is-sending="isSending"
      :show-new-post="channelMode"
      :load-members="loadMembers"
      @cancel-reply="quoteTo = null"
      @send="onSend"
      @photos="photosToSend = $event"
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
