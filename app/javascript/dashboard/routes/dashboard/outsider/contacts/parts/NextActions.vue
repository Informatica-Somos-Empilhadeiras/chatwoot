<script setup>
// OUTSIDER (Contatos): "1 Próxima ação" da página da pessoa, da empresa e do painel do contato no chat. O primeiro item
// aberto (tarefa do negócio, retorno marcado, follow-up do ERP) fica em destaque com Ligar e Registrar; os outros vão
// numa linha "Depois". Os itens vêm de Outsider::Crm::Agenda#next_for_contact (o mesmo formato da Agenda).
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import {
  agendaContext,
  dayLabel,
  docLabel,
  isOverdue,
  openContactLog,
  timeLabel,
} from '../../agenda/contactLog';
import { useContactActions } from '../../agenda/contactActions';

const props = defineProps({
  items: { type: Array, default: () => [] },
  error: { type: String, default: '' },
  // quem atende quando o item não tem pessoa (follow-up do ERP sem contato no chat)
  fallbackContact: { type: Object, default: null },
  emptyText: { type: String, default: '' },
  compact: { type: Boolean, default: false },
});

const { t } = useI18n();
const actions = useContactActions();

const first = computed(() => props.items[0] || null);
const later = computed(() => props.items.slice(1, 3));

const contactOf = item => item.contact || props.fallbackContact || null;
const phoneOf = item =>
  item.contact?.phone_number || props.fallbackContact?.phone_number || '';

const context = item => ({
  ...agendaContext(item),
  contact: contactOf(item),
});

const late = item => isOverdue(item.due_at);

const titleOf = item => {
  if (item.source === 'call') return t('OUTSIDER_AGENDA.SOURCE.CALL_TITLE');
  if (item.source === 'callback')
    return item.title || t('OUTSIDER_AGENDA.SOURCE.CALLBACK_TITLE');
  return item.title || '';
};

const sourceText = item => {
  const who = item.assignee?.name || item.person?.name;
  const note =
    item.source === 'task' ? item.note : item.note && `"${item.note}"`;
  const label = {
    erp: t('OUTSIDER_AGENDA.NEXT.FROM_ERP'),
    task: t('OUTSIDER_AGENDA.NEXT.FROM_TASK', {
      code: item.opportunity?.code || '',
    }),
    callback: t('OUTSIDER_AGENDA.NEXT.FROM_CALLBACK'),
    call: t('OUTSIDER_AGENDA.NEXT.FROM_CALL'),
  }[item.source];
  return [label, note, who].filter(Boolean).join(' · ');
};

const laterText = item =>
  item.doc
    ? docLabel(t, item.doc.kind, item.doc.numero)
    : titleOf(item) || item.note || '';

const call = item => actions.call(phoneOf(item), context(item));
const register = item => openContactLog(context(item));
</script>

<template>
  <div>
    <div
      v-if="!first"
      class="flex items-center gap-2 px-4 py-3 text-sm rounded-xl text-n-slate-11 bg-n-alpha-1"
    >
      <Icon
        :icon="error ? 'i-lucide-triangle-alert' : 'i-lucide-calendar-check'"
        class="size-4 shrink-0"
        :class="error ? 'text-n-amber-11' : 'text-n-slate-10'"
      />
      {{
        error
          ? t('OUTSIDER_AGENDA.ERP_DOWN')
          : emptyText || t('OUTSIDER_AGENDA.NEXT.EMPTY')
      }}
    </div>

    <div
      v-else
      class="overflow-hidden rounded-xl outline outline-1 -outline-offset-1"
      :class="
        late(first)
          ? 'bg-n-ruby-2 outline-n-ruby-6'
          : 'bg-n-teal-2 outline-n-teal-6'
      "
    >
      <div
        class="flex gap-3"
        :class="compact ? 'flex-col p-3' : 'flex-wrap items-center p-4'"
      >
        <div
          v-if="!compact"
          class="flex flex-col items-center justify-center w-16 shrink-0"
        >
          <span
            class="text-xs font-medium uppercase"
            :class="late(first) ? 'text-n-ruby-11' : 'text-n-teal-11'"
          >
            {{
              late(first)
                ? t('OUTSIDER_AGENDA.LATE')
                : dayLabel(t, first.due_at)
            }}
          </span>
          <span class="text-xl font-medium text-n-slate-12">
            {{
              late(first) ? dayLabel(t, first.due_at) : timeLabel(first.due_at)
            }}
          </span>
        </div>
        <div class="flex flex-col flex-1 min-w-0 gap-0.5">
          <span
            v-if="compact"
            class="text-xs font-medium"
            :class="late(first) ? 'text-n-ruby-11' : 'text-n-teal-11'"
          >
            {{ dayLabel(t, first.due_at) }} {{ timeLabel(first.due_at) }}
            <template v-if="first.source === 'erp'">
              · {{ t('OUTSIDER_AGENDA.NEXT.FROM_ERP') }}
            </template>
          </span>
          <span class="text-sm font-medium text-n-slate-12">
            <template v-if="first.doc">
              {{ t('OUTSIDER_AGENDA.NEXT.CALL_ABOUT') }}
              <router-link
                :to="
                  actions.docRoute(
                    first.doc.kind,
                    first.doc.empresa,
                    first.doc.numero
                  )
                "
                class="text-n-blue-11 hover:underline"
              >
                {{ docLabel(t, first.doc.kind, first.doc.numero) }}
              </router-link>
            </template>
            <template v-else>{{ titleOf(first) }}</template>
          </span>
          <span
            class="text-xs text-n-slate-11"
            :class="compact ? 'truncate' : 'line-clamp-2'"
          >
            {{ compact ? first.note || titleOf(first) : sourceText(first) }}
          </span>
        </div>
        <div class="flex items-center gap-2 shrink-0">
          <Button
            v-if="phoneOf(first)"
            sm
            teal
            icon="i-lucide-phone-outgoing"
            :label="t('OUTSIDER_AGENDA.ACTIONS.CALL')"
            @click="call(first)"
          />
          <Button
            sm
            slate
            faded
            icon="i-lucide-notebook-pen"
            :label="t('OUTSIDER_AGENDA.ACTIONS.REGISTER')"
            @click="register(first)"
          />
        </div>
      </div>
      <div
        v-if="later.length && !compact"
        class="flex flex-wrap gap-x-5 gap-y-1 px-4 py-2 text-xs border-t text-n-slate-11 border-n-weak"
      >
        <span>{{ t('OUTSIDER_AGENDA.NEXT.LATER') }}</span>
        <span
          v-for="item in later"
          :key="item.key"
          class="font-medium text-n-slate-12"
        >
          {{ dayLabel(t, item.due_at) }} {{ laterText(item) }}
        </span>
      </div>
    </div>
  </div>
</template>
