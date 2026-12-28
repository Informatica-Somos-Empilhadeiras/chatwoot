<script setup>
// OUTSIDER (Teams com jeito de WhatsApp): um balão da conversa no celular. Nos grupos e canais, o nome colorido de quem
// escreveu em cima e a foto pequena embaixo, à esquerda, na última de cada sequência. Fotos primeiro e a legenda embaixo;
// a hora e os ✓ no canto. Na publicação do canal que tem respostas, a linha "3 respostas · última às 10:05" abre todas.
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import TeamsAttachments from '../TeamsAttachments.vue';
import TeamsReactions from '../TeamsReactions.vue';
import TeamsText from '../TeamsText.vue';
import TeamsTicks from '../TeamsTicks.vue';
import { QUICK } from '../batches/batchStore';
import { mediaOf } from '../teamsMedia';
import { dayKey, dayMonth, timeOf } from '../helpers';

const props = defineProps({
  // linha de teamsRows: { message, quote, group, first, last }
  row: { type: Object, required: true },
  canWrite: { type: Boolean, default: false },
  // grupo ou canal: nome e foto de quem escreveu
  showNames: { type: Boolean, default: false },
  colorOf: { type: Function, required: true },
  quoteTitle: { type: Function, required: true },
  ticks: { type: String, default: 'sent' },
  seenNames: { type: Array, default: () => [] },
  // álbum mandado em lote daqui
  sentInBatch: { type: Boolean, default: false },
  // { count, last }: respostas da publicação
  replies: { type: Object, default: null },
});
const emit = defineEmits(['jump', 'openPost', 'retry', 'reacted']);

const { t } = useI18n();
const message = computed(() => props.row.message);
const named = computed(() => props.showNames && !message.value.mine);
const photos = computed(() => props.row.group.flatMap(mediaOf).length);
// a hora do álbum é a da última foto
const time = computed(() => timeOf(props.row.group.at(-1).sent_at));
const repliesText = computed(() => {
  const { count, last } = props.replies;
  const when =
    dayKey(last) === dayKey(new Date())
      ? t('OUTSIDER_TEAMS_AREA.PHONE.REPLIES_AT', { time: timeOf(last) })
      : t('OUTSIDER_TEAMS_AREA.PHONE.REPLIES_ON', { day: dayMonth(last) });
  return t('OUTSIDER_TEAMS_AREA.PHONE.REPLIES', { count, when }, count);
});
</script>

<template>
  <div
    class="tms-line"
    :class="{ 'is-mine': message.mine, 'is-first': row.first }"
  >
    <span v-if="named" class="tms-line__face">
      <Avatar
        v-if="row.last"
        :name="message.sender_name || '?'"
        :src="message.sender_photo || ''"
        :size="28"
        rounded-full
      />
    </span>
    <div class="min-w-0">
      <div
        class="tms-bubble"
        :class="{
          'tms-mine': message.mine,
          'is-first': row.first,
          'tms-mention': message.mentions_me,
        }"
      >
        <b
          v-if="named && row.first"
          class="block text-[13px] font-semibold truncate"
          :style="{ color: colorOf(message.sender_name) }"
        >
          {{ message.sender_name }}
        </b>
        <span
          v-if="message.mentions_me"
          class="block px-1.5 my-0.5 text-[11px] font-semibold rounded-md w-max tms-soft"
        >
          {{ `@ ${t('OUTSIDER_TEAMS_AREA.MENTIONED_YOU')}` }}
        </span>
        <button
          v-if="row.quote"
          type="button"
          class="tms-quote"
          @click="emit('jump', row.quote)"
        >
          <b class="block truncate tms-text">{{ quoteTitle(row.quote) }}</b>
          <span class="line-clamp-2">{{ row.quote.text }}</span>
        </button>
        <i v-if="message.deleted" class="text-n-slate-10">
          {{ t('OUTSIDER_TEAMS_AREA.DELETED') }}
        </i>
        <template v-else>
          <b v-if="message.subject" class="block">{{ message.subject }}</b>
          <TeamsAttachments
            compact
            :message="message"
            :group="row.group.length > 1 ? row.group : null"
          />
          <TeamsText
            v-if="message.content"
            class="break-words whitespace-pre-wrap"
            :class="{ 'tms-caption': message.attachments?.length }"
            :text="message.content"
          />
          <b
            v-if="sentInBatch && photos > QUICK"
            class="flex items-center gap-1 mt-1 text-sm font-semibold tms-text"
            data-teams-album-sent
          >
            {{ t('OUTSIDER_TEAMS_AREA.BATCH.SENT', { count: photos }, photos) }}
          </b>
        </template>
        <span class="tms-stamp" :class="{ 'has-footer': replies }">
          <template v-if="message.edited_at && !message.deleted">
            {{ t('OUTSIDER_TEAMS_AREA.EDITED') }}
          </template>
          {{ time }}
          <TeamsTicks
            v-if="message.mine && !message.deleted"
            :state="ticks"
            :names="seenNames"
          />
        </span>
        <button
          v-if="replies"
          type="button"
          class="tms-replies"
          data-teams-open-post
          @click="emit('openPost', message.graph_id)"
        >
          <Icon icon="i-lucide-message-circle" class="size-4 shrink-0" />
          <span class="truncate">{{ repliesText }}</span>
        </button>
      </div>
      <TeamsReactions
        :message="message"
        :can-react="canWrite"
        :align-end="message.mine"
        only="chips"
        @updated="emit('reacted', $event)"
      />
      <button
        v-if="message.status === 'failed'"
        type="button"
        class="flex items-center gap-1 mt-1 text-xs font-semibold ms-auto text-n-ruby-11"
        data-teams-retry
        @click="emit('retry', message)"
      >
        <Icon icon="i-lucide-circle-alert" class="size-3.5" />
        {{
          `${t('OUTSIDER_TEAMS_AREA.FAILED')}. ${t('OUTSIDER_TEAMS_AREA.RETRY')}`
        }}
      </button>
    </div>
  </div>
</template>
