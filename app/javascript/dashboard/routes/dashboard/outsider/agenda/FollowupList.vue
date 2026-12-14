<script setup>
// OUTSIDER (Agenda): follow-ups do ERP numa lista (painel da Agenda, aba Follow-ups do documento no ERP, faixa do
// negócio e página da empresa). Cada linha: o documento, a situação, a data de retorno, a observação e o vendedor.
// As ações (Ligar, Registrar) vêm pelo slot "actions".
import { useI18n } from 'vue-i18n';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { docLabel, dayLabel, timeLabel, isOverdue } from './contactLog';

defineProps({
  items: { type: Array, default: () => [] },
  // sem o nome do documento (a lista é de um documento só)
  hideDoc: { type: Boolean, default: false },
  emptyText: { type: String, default: '' },
});

const { t } = useI18n();

const STATUS = {
  ABERTO: {
    icon: 'i-lucide-clipboard-list',
    tone: 'bg-n-amber-3 text-n-amber-11',
  },
  CONCLUÍDO: {
    icon: 'i-lucide-clipboard-check',
    tone: 'bg-n-alpha-2 text-n-slate-11',
  },
  CONCLUIDO: {
    icon: 'i-lucide-clipboard-check',
    tone: 'bg-n-alpha-2 text-n-slate-11',
  },
  CANCELADO: {
    icon: 'i-lucide-clipboard-x',
    tone: 'bg-n-alpha-2 text-n-slate-10',
  },
};
const look = status =>
  STATUS[String(status || '').toUpperCase()] || STATUS['CONCLUÍDO'];
const open = item => String(item.status || '').toUpperCase() === 'ABERTO';
const when = item => {
  const value = open(item) ? item.retorno : item.concluido || item.inclusao;
  return value ? `${dayLabel(t, value)} ${timeLabel(value)}`.trim() : '';
};
</script>

<template>
  <p v-if="!items.length && emptyText" class="mb-0 text-sm text-n-slate-10">
    {{ emptyText }}
  </p>
  <ul v-else class="flex flex-col gap-3 mb-0 list-none">
    <li v-for="item in items" :key="item.key" class="flex items-start gap-3">
      <span
        class="flex items-center justify-center rounded-full size-7 shrink-0"
        :class="look(item.status).tone"
      >
        <Icon :icon="look(item.status).icon" class="size-3.5" />
      </span>
      <div class="flex flex-col flex-1 min-w-0 gap-0.5">
        <span class="text-sm text-n-slate-12">
          <template v-if="!hideDoc && item.kind">
            {{ docLabel(t, item.kind, item.codigo_origem) }} ·
          </template>
          <template v-else-if="!hideDoc">{{ item.origem }} ·</template>
          {{ t('OUTSIDER_AGENDA.FOLLOWUPS.ITEM', { status: item.status }) }}
          <span
            class="text-xs"
            :class="
              open(item) && isOverdue(item.retorno)
                ? 'font-medium text-n-ruby-11'
                : 'text-n-slate-10'
            "
          >
            {{ when(item) }}
          </span>
        </span>
        <span class="text-xs text-n-slate-11 line-clamp-2">
          {{ item.observacao || '—' }}
          <template v-if="item.vendedor"> · {{ item.vendedor }}</template>
        </span>
      </div>
      <slot name="actions" :item="item" />
    </li>
  </ul>
</template>
