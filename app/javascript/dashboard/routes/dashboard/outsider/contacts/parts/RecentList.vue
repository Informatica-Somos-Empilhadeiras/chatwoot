<script setup>
// OUTSIDER (Contatos): "3 Últimos contatos", do mais novo para o mais antigo: ligações (com "Gravada"; ouvir fica só
// para o administrador, na Telefonia e no negócio), registros feitos no "Registrar contato", conversas do chat e, na
// empresa, os follow-ups do ERP. A conversa abre no chat.
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute } from 'vue-router';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { formatDuration } from '../../voice/format';
import {
  conversationPath,
  dayLabel,
  docLabel,
  timeLabel,
} from '../../agenda/contactLog';

const props = defineProps({
  events: { type: Array, default: () => [] },
  // empresa: mostra de quem é cada contato
  showPerson: { type: Boolean, default: false },
  limit: { type: Number, default: 6 },
  error: { type: String, default: '' },
});

const { t } = useI18n();
const route = useRoute();

const shown = computed(() => props.events.slice(0, props.limit));

const ICONS = {
  call: 'i-lucide-phone',
  log: 'i-lucide-notebook-pen',
  conversation: 'i-lucide-message-circle',
  followup: 'i-lucide-clipboard-list',
};
const TONES = {
  call: 'bg-n-teal-3 text-n-teal-11',
  log: 'bg-n-iris-3 text-n-iris-11',
  conversation: 'bg-n-blue-3 text-n-blue-11',
  followup: 'bg-n-amber-3 text-n-amber-11',
};

const iconOf = event => {
  if (event.type !== 'call') return ICONS[event.type];
  if (['missed', 'unanswered', 'busy', 'failed'].includes(event.status))
    return 'i-lucide-phone-missed';
  return event.direction === 'inbound'
    ? 'i-lucide-phone-incoming'
    : 'i-lucide-phone-outgoing';
};

const person = event =>
  props.showPerson && event.person ? event.person : null;

const titleOf = event => {
  if (event.type === 'call') {
    const answered = event.status === 'answered';
    return [
      answered
        ? t('OUTSIDER_AGENDA.RECENT.CALL')
        : t('OUTSIDER_AGENDA.RECENT.CALL_MISSED'),
      event.user?.name,
      person(event),
      answered && event.talk_seconds ? formatDuration(event.talk_seconds) : '',
    ]
      .filter(Boolean)
      .join(' · ');
  }
  if (event.type === 'log')
    return [
      t('OUTSIDER_AGENDA.RECENT.LOG'),
      t(`OUTSIDER_AGENDA.RESULTS.${String(event.result).toUpperCase()}`),
      event.user?.name,
      person(event),
    ]
      .filter(Boolean)
      .join(' · ');
  if (event.type === 'followup')
    return [
      t('OUTSIDER_AGENDA.RECENT.FOLLOWUP'),
      event.kind ? docLabel(t, event.kind, event.numero) : event.origem,
      event.user_name,
    ]
      .filter(Boolean)
      .join(' · ');
  return [
    t('OUTSIDER_AGENDA.RECENT.CONVERSATION', { id: event.display_id }),
    event.inbox,
    person(event),
  ]
    .filter(Boolean)
    .join(' · ');
};

const textOf = event => {
  if (event.type === 'log') {
    let doc = '';
    if (event.numero)
      doc = event.kind
        ? docLabel(t, event.kind, event.numero)
        : `${event.origem} ${event.numero}`;
    return [doc, event.note].filter(Boolean).join(' · ');
  }
  return event.text || event.note || '';
};

const when = event =>
  [dayLabel(t, event.at), timeLabel(event.at)].filter(Boolean).join(' ');
</script>

<template>
  <div
    v-if="!shown.length"
    class="flex items-center gap-2 px-4 py-3 text-sm rounded-xl text-n-slate-11 bg-n-alpha-1"
  >
    <Icon
      :icon="error ? 'i-lucide-triangle-alert' : 'i-lucide-history'"
      class="size-4 shrink-0 text-n-slate-10"
    />
    {{
      error ? t('OUTSIDER_AGENDA.ERP_DOWN') : t('OUTSIDER_AGENDA.RECENT.EMPTY')
    }}
  </div>
  <ul
    v-else
    class="flex flex-col gap-3 p-4 mb-0 list-none rounded-xl bg-n-solid-2 outline outline-1 -outline-offset-1 outline-n-container"
  >
    <li
      v-for="(event, index) in shown"
      :key="`${event.type}:${event.at}:${index}`"
      class="flex gap-3"
    >
      <span
        class="inline-flex items-center justify-center rounded-full size-7 shrink-0"
        :class="TONES[event.type]"
      >
        <Icon :icon="iconOf(event)" class="size-3.5" />
      </span>
      <div class="flex flex-col min-w-0 gap-0.5">
        <span class="text-sm text-n-slate-12">
          <router-link
            v-if="event.type === 'conversation' && event.display_id"
            :to="conversationPath(route.params.accountId, event.display_id)"
            class="hover:underline"
          >
            {{ titleOf(event) }}
          </router-link>
          <template v-else>{{ titleOf(event) }}</template>
          <span class="ml-1 text-xs text-n-slate-10">{{ when(event) }}</span>
          <span
            v-if="event.type === 'call' && event.recorded"
            class="inline-flex items-center gap-1 ml-2 text-xs text-n-slate-10"
            :title="t('OUTSIDER_AGENDA.CALLS.RECORDED_LOCK')"
          >
            <Icon icon="i-lucide-lock" class="size-3" />
            {{ t('OUTSIDER_AGENDA.CALLS.RECORDED') }}
          </span>
          <span
            v-if="
              event.erp_status === 'concluded' || event.erp_status === 'created'
            "
            class="ml-2 text-xs text-n-teal-11"
          >
            {{ t('OUTSIDER_AGENDA.TIMELINE.ERP_DONE') }}
          </span>
        </span>
        <span v-if="textOf(event)" class="text-xs text-n-slate-11 line-clamp-2">
          {{ textOf(event) }}
        </span>
      </div>
    </li>
    <slot />
  </ul>
</template>
