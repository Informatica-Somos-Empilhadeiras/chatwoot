<script setup>
// OUTSIDER (Agenda): painel ao lado da Agenda com o item escolhido. Ligar (abre o Registrar quando acabar), WhatsApp
// (abre a conversa), abrir o documento do ERP, ver a empresa e abrir o negócio; os dados do retorno, o contato e, para
// documento do ERP, os follow-ups do documento ou de todo o processo (orçamento -> OS -> pedido).
import { ref, computed, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import ErpAPI from 'dashboard/api/outsider/erp';
import AgendaAPI from 'dashboard/api/outsider/agenda';
import Button from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import FollowupList from './FollowupList.vue';
import { companyName } from '../erp/erpStore';
import { formatPhone } from '../voice/format';
import {
  agendaContext,
  dayLabel,
  docIcon,
  docLabel,
  docTone,
  followupContext,
  openContactLog,
  timeLabel,
} from './contactLog';
import { useContactActions } from './contactActions';

const props = defineProps({
  item: { type: Object, default: null },
  writeCompanies: { type: Array, default: () => [] },
});

const emit = defineEmits(['close', 'openDeal']);

const { t } = useI18n();
const actions = useContactActions();

const whole = ref(true);
const loading = ref(false);
const followups = ref([]);
let sequence = 0;

const doc = computed(() => props.item?.doc || null);
const contact = computed(() => props.item?.contact || null);
const client = computed(() => props.item?.client || null);

const title = computed(() => {
  const item = props.item;
  if (!item) return '';
  if (doc.value) return docLabel(t, doc.value.kind, doc.value.numero);
  if (item.source === 'call') return t('OUTSIDER_AGENDA.SOURCE.CALL_TITLE');
  if (item.source === 'callback')
    return item.title || t('OUTSIDER_AGENDA.SOURCE.CALLBACK_TITLE');
  return item.title || '';
});

const subtitle = computed(() =>
  [
    client.value?.nome || contact.value?.name,
    client.value?.empresa ? companyName(client.value.empresa) : '',
  ]
    .filter(Boolean)
    .join(' · ')
);

const whenText = value =>
  value ? `${dayLabel(t, value)}, ${timeLabel(value)}` : '—';

const responsible = computed(
  () => props.item?.assignee?.name || props.item?.person?.name || '—'
);

const loadFollowups = async () => {
  const current = doc.value;
  followups.value = [];
  if (!current?.kind) return;
  sequence += 1;
  const mine = sequence;
  loading.value = true;
  try {
    let docs = [`${current.kind}:${current.empresa}:${current.numero}`];
    if (whole.value && ['quotes', 'orders', 'sales'].includes(current.kind)) {
      try {
        const { data } = await ErpAPI.record(
          current.kind,
          current.empresa,
          current.numero
        );
        const chain = (data.chain || []).filter(node => node.numero);
        if (chain.length)
          docs = chain.map(
            node =>
              `${node.kind}:${node.company || current.empresa}:${node.numero}`
          );
      } catch {
        // sem acesso ao documento: só os follow-ups dele
      }
    }
    const { data } = await AgendaAPI.followups({ docs, view: 'all' });
    if (mine === sequence) followups.value = data.payload;
  } catch {
    if (mine === sequence) followups.value = [];
  } finally {
    if (mine === sequence) loading.value = false;
  }
};

watch(() => props.item?.key, loadFollowups, { immediate: true });
watch(whole, loadFollowups);

const callNow = () =>
  actions.call(contact.value?.phone_number || props.item?.number, {
    ...agendaContext(props.item),
  });

const register = () => openContactLog(agendaContext(props.item));
</script>

<template>
  <aside
    v-if="item"
    class="fixed inset-y-0 right-0 z-40 flex flex-col w-full border-l shadow-xl sm:w-[28rem] bg-n-solid-1 border-n-weak"
  >
    <header class="flex items-start gap-3 px-5 pt-5 pb-3">
      <div class="flex flex-col flex-1 min-w-0 gap-1">
        <h2
          class="flex items-center gap-2 mb-0 text-lg font-medium text-n-slate-12"
        >
          <span class="truncate">{{ title }}</span>
          <span
            v-if="item.status"
            class="px-1.5 py-0.5 text-[11px] font-medium rounded bg-n-amber-3 text-n-amber-11 shrink-0"
          >
            {{ item.status }}
          </span>
        </h2>
        <span class="text-sm truncate text-n-slate-11">{{ subtitle }}</span>
      </div>
      <Button
        type="button"
        sm
        ghost
        slate
        icon="i-lucide-x"
        :title="t('OUTSIDER_AGENDA.DETAIL.CLOSE')"
        @click="emit('close')"
      />
    </header>

    <div class="flex flex-wrap gap-2 px-5 pb-4">
      <Button
        v-if="contact?.phone_number || item.number"
        sm
        teal
        icon="i-lucide-phone-outgoing"
        :label="t('OUTSIDER_AGENDA.ACTIONS.CALL')"
        @click="callNow"
      />
      <Button
        v-if="contact?.id"
        sm
        faded
        slate
        icon="i-lucide-message-circle"
        :label="t('OUTSIDER_AGENDA.ACTIONS.WHATSAPP')"
        @click="actions.openConversation(contact)"
      />
      <router-link
        v-if="doc"
        v-slot="{ navigate }"
        :to="actions.docRoute(doc.kind, doc.empresa, doc.numero)"
        custom
      >
        <Button
          sm
          faded
          slate
          :icon="docIcon(doc.kind)"
          :label="t('OUTSIDER_AGENDA.ACTIONS.OPEN_DOC')"
          @click="navigate"
        />
      </router-link>
      <router-link
        v-if="client?.codigo"
        v-slot="{ navigate }"
        :to="actions.companyRoute(client.empresa, client.codigo)"
        custom
      >
        <Button
          sm
          faded
          slate
          icon="i-lucide-building-2"
          :label="t('OUTSIDER_AGENDA.ACTIONS.COMPANY')"
          @click="navigate"
        />
      </router-link>
      <Button
        v-if="item.opportunity"
        sm
        faded
        slate
        icon="i-lucide-handshake"
        :label="t('OUTSIDER_AGENDA.ACTIONS.OPEN_DEAL')"
        @click="emit('openDeal', item.opportunity)"
      />
      <Button
        v-if="item.source !== 'log'"
        sm
        faded
        slate
        icon="i-lucide-notebook-pen"
        :label="t('OUTSIDER_AGENDA.ACTIONS.REGISTER')"
        @click="register"
      />
    </div>

    <div
      class="flex flex-col flex-1 min-h-0 gap-5 px-5 pb-6 overflow-y-auto border-t border-n-weak pt-4"
    >
      <div class="grid grid-cols-2 gap-x-4 gap-y-3">
        <div class="flex flex-col gap-0.5">
          <span
            class="text-xs font-medium tracking-wide uppercase text-n-slate-10"
          >
            {{ t('OUTSIDER_AGENDA.DETAIL.WHEN') }}
          </span>
          <span class="text-sm text-n-slate-12">
            {{ whenText(item.due_at || item.done_at) }}
          </span>
        </div>
        <div class="flex flex-col gap-0.5">
          <span
            class="text-xs font-medium tracking-wide uppercase text-n-slate-10"
          >
            {{ t('OUTSIDER_AGENDA.DETAIL.RESPONSIBLE') }}
          </span>
          <span class="text-sm text-n-slate-12">{{ responsible }}</span>
        </div>
        <div v-if="item.since" class="flex flex-col gap-0.5">
          <span
            class="text-xs font-medium tracking-wide uppercase text-n-slate-10"
          >
            {{ t('OUTSIDER_AGENDA.DETAIL.SINCE') }}
          </span>
          <span class="text-sm text-n-slate-12">{{
            whenText(item.since)
          }}</span>
        </div>
        <div v-if="item.opportunity" class="flex flex-col gap-0.5">
          <span
            class="text-xs font-medium tracking-wide uppercase text-n-slate-10"
          >
            {{ t('OUTSIDER_AGENDA.DETAIL.DEAL') }}
          </span>
          <button
            type="button"
            class="text-sm text-left truncate text-n-blue-11 hover:underline"
            @click="emit('openDeal', item.opportunity)"
          >
            {{ item.opportunity.code }} · {{ item.opportunity.title }}
          </button>
        </div>
      </div>

      <p
        v-if="item.note && item.note !== title"
        class="px-4 py-3 mb-0 text-sm whitespace-pre-line rounded-xl bg-n-alpha-1 text-n-slate-12"
      >
        {{ item.note }}
      </p>

      <div
        v-if="contact || item.number"
        class="flex flex-col gap-1 px-4 py-3 rounded-xl bg-n-alpha-1"
      >
        <span
          class="text-xs font-medium tracking-wide uppercase text-n-slate-10"
        >
          {{ t('OUTSIDER_AGENDA.DETAIL.CONTACT') }}
        </span>
        <router-link
          v-if="contact?.id"
          :to="actions.personRoute(contact.id)"
          class="text-sm text-n-slate-12 hover:underline"
        >
          {{ contact.name }}
        </router-link>
        <span class="text-sm text-n-slate-11">
          {{ formatPhone(contact?.phone_number || item.number) }}
        </span>
      </div>
      <p
        v-else-if="item.source === 'erp'"
        class="flex items-start gap-2 px-4 py-3 mb-0 text-xs rounded-xl bg-n-amber-2 text-n-amber-12"
      >
        <Icon icon="i-lucide-info" class="mt-0.5 size-3.5 shrink-0" />
        {{ t('OUTSIDER_AGENDA.DETAIL.NO_CONTACT') }}
      </p>

      <section v-if="doc" class="flex flex-col gap-3">
        <div class="flex items-center justify-between gap-2">
          <span
            class="text-xs font-medium tracking-wide uppercase text-n-slate-10"
          >
            {{
              whole
                ? t('OUTSIDER_AGENDA.DETAIL.FOLLOWUPS_PROCESS')
                : t('OUTSIDER_AGENDA.DETAIL.FOLLOWUPS_DOC')
            }}
          </span>
          <label
            class="flex items-center gap-2 mb-0 text-xs cursor-pointer text-n-slate-11"
          >
            {{ t('OUTSIDER_AGENDA.DETAIL.WHOLE') }}
            <input v-model="whole" type="checkbox" class="size-3.5" />
          </label>
        </div>
        <div v-if="loading" class="flex justify-center py-4">
          <Spinner class="text-n-slate-10" />
        </div>
        <FollowupList
          v-else
          :items="followups"
          :empty-text="t('OUTSIDER_AGENDA.FOLLOWUPS.EMPTY')"
        >
          <template #actions="{ item: row }">
            <Button
              v-if="row.status === 'ABERTO' && row.key !== item.key.slice(4)"
              xs
              ghost
              slate
              icon="i-lucide-notebook-pen"
              :title="t('OUTSIDER_AGENDA.ACTIONS.REGISTER')"
              @click="openContactLog(followupContext(row, writeCompanies))"
            />
          </template>
        </FollowupList>
      </section>
      <span
        v-if="doc"
        class="inline-flex items-center gap-1.5 text-xs text-n-slate-10"
      >
        <span class="rounded size-2" :class="docTone(doc.kind)" />
        {{ t('OUTSIDER_AGENDA.DETAIL.ERP_HINT') }}
      </span>
    </div>
  </aside>
</template>
