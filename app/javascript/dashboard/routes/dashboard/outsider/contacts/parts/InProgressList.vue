<script setup>
// OUTSIDER (Contatos): "2 Em andamento": negócios abertos do CRM e documentos abertos do ERP (orçamentos em negociação,
// OS abertas e, na empresa, contratos de locação ativos). Clicar abre o negócio no CRM ou o documento no ERP; no painel
// do chat (compact) o negócio abre a aba CRM da conversa (evento openDeal).
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRouter } from 'vue-router';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { formatMoney as formatCents } from '../../crm/helpers';
import {
  formatDate,
  formatMoney,
  quoteClass,
  substatusClass,
} from '../../erp/erpStore';
import { docIcon, docLabel, docTone } from '../../agenda/contactLog';
import { useContactActions } from '../../agenda/contactActions';

const props = defineProps({
  deals: { type: Array, default: () => [] },
  docs: { type: Array, default: () => [] },
  error: { type: String, default: '' },
  emptyText: { type: String, default: '' },
  compact: { type: Boolean, default: false },
});

const emit = defineEmits(['openDeal']);

const { t } = useI18n();
const router = useRouter();
const actions = useContactActions();

const empty = computed(() => !props.deals.length && !props.docs.length);

const docStatus = doc =>
  doc.kind === 'orders' ? doc.substatus || doc.status : doc.status;
const statusClass = doc =>
  doc.kind === 'orders'
    ? substatusClass(docStatus(doc))
    : quoteClass(docStatus(doc));

const docText = doc =>
  [
    formatDate(doc.data),
    props.compact ? '' : doc.pessoa || doc.equipamento || doc.tipo,
  ]
    .filter(Boolean)
    .join(' · ');

const dealText = deal =>
  [deal.title, props.compact ? '' : deal.unit, deal.stage]
    .filter(Boolean)
    .join(' · ');

const openDeal = deal => {
  if (props.compact) emit('openDeal', deal);
  else router.push(actions.dealRoute(deal.id));
};

const openDoc = doc =>
  router.push(actions.docRoute(doc.kind, doc.banco, doc.numero));
</script>

<template>
  <div
    v-if="empty"
    class="flex items-center gap-2 px-4 py-3 text-sm rounded-xl text-n-slate-11 bg-n-alpha-1"
  >
    <Icon
      :icon="error ? 'i-lucide-triangle-alert' : 'i-lucide-inbox'"
      class="size-4 shrink-0"
      :class="error ? 'text-n-amber-11' : 'text-n-slate-10'"
    />
    {{
      error
        ? t('OUTSIDER_AGENDA.ERP_DOWN')
        : emptyText || t('OUTSIDER_AGENDA.PROGRESS.EMPTY')
    }}
  </div>
  <ul
    v-else
    class="flex flex-col mb-0 overflow-hidden list-none divide-y rounded-xl bg-n-solid-2 outline outline-1 -outline-offset-1 outline-n-container divide-n-weak"
  >
    <li v-for="deal in deals" :key="`deal:${deal.id}`">
      <button
        type="button"
        class="flex items-center w-full gap-3 text-left hover:bg-n-alpha-1"
        :class="compact ? 'px-3 py-2' : 'px-4 py-2.5'"
        @click="openDeal(deal)"
      >
        <span
          class="inline-flex items-center gap-1 px-1.5 py-0.5 text-xs rounded-md shrink-0 bg-n-alpha-2 text-n-slate-11"
        >
          <Icon icon="i-lucide-handshake" class="size-3.5" />
          {{ deal.code }}
        </span>
        <span class="flex-1 min-w-0 text-sm truncate text-n-slate-12">
          {{ dealText(deal) }}
        </span>
        <span
          v-if="!compact"
          class="px-2 py-0.5 text-xs rounded-full shrink-0 bg-n-blue-3 text-n-blue-11"
        >
          {{ t('OUTSIDER_AGENDA.PROGRESS.OPEN') }}
        </span>
        <span class="text-sm font-medium shrink-0 text-n-slate-12">
          {{ formatCents(deal.value_cents) }}
        </span>
        <Icon
          icon="i-lucide-chevron-right"
          class="size-4 shrink-0 text-n-slate-10"
        />
      </button>
    </li>
    <li v-for="doc in docs" :key="`${doc.kind}:${doc.banco}:${doc.numero}`">
      <button
        type="button"
        class="flex items-center w-full gap-3 text-left hover:bg-n-alpha-1"
        :class="compact ? 'px-3 py-2' : 'px-4 py-2.5'"
        @click="openDoc(doc)"
      >
        <span
          class="inline-flex items-center gap-1 px-1.5 py-0.5 text-xs rounded-md shrink-0"
          :class="docTone(doc.kind)"
        >
          <Icon :icon="docIcon(doc.kind)" class="size-3.5" />
          {{ docLabel(t, doc.kind, doc.numero) }}
        </span>
        <span class="flex-1 min-w-0 text-sm truncate text-n-slate-11">
          {{ docText(doc) }}
        </span>
        <span
          v-if="docStatus(doc)"
          class="px-2 py-0.5 text-xs rounded-full shrink-0 truncate max-w-[9rem]"
          :class="statusClass(doc)"
        >
          {{ docStatus(doc) }}
        </span>
        <span
          v-if="doc.total"
          class="text-sm font-medium shrink-0 text-n-slate-12"
        >
          {{ formatMoney(doc.total) }}
        </span>
        <Icon
          icon="i-lucide-chevron-right"
          class="size-4 shrink-0 text-n-slate-10"
        />
      </button>
    </li>
  </ul>
</template>
