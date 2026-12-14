<script setup>
// OUTSIDER (Contatos): o painel do contato na conversa no mesmo modelo da página da pessoa, para não confundir quem
// usa: os dados do contato (copiar com um clique, Editar, "Abrir" a página da pessoa), Ligar / Agendar / Negócio /
// Avisar no WhatsApp, 1 Próxima ação, 2 Em andamento e o cartão da empresa com "Ver empresa". O resto do painel do
// Chatwoot (ações da conversa, macros, atributos...) fica embaixo, em "Mais desta conversa" (ContactPanel.vue).
import { ref, computed, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { emitter } from 'shared/helpers/mitt';
import AgendaAPI from 'dashboard/api/outsider/agenda';
import Button from 'dashboard/components-next/button/Button.vue';
import EditContact from 'dashboard/routes/dashboard/conversation/contact/EditContact.vue';
import CopyField from './parts/CopyField.vue';
import StepTitle from './parts/StepTitle.vue';
import NextActions from './parts/NextActions.vue';
import InProgressList from './parts/InProgressList.vue';
import CompanyCard from './parts/CompanyCard.vue';
import { formatPhone } from '../voice/format';
import { contactLog, openSchedule } from '../agenda/contactLog';
import { askWhatsappNotice, useContactActions } from '../agenda/contactActions';
import { OPEN_CRM_TAB_EVENT, crmState } from '../crm/crmStore';

const props = defineProps({
  contact: { type: Object, default: () => ({}) },
});

const { t } = useI18n();
const actions = useContactActions();

const data = ref(null);
const editing = ref(false);
let sequence = 0;

const list = value => (Array.isArray(value) ? value : []);
const errorOf = value => (Array.isArray(value) ? '' : value?.error || '');

const access = computed(() => data.value?.access || {});
const companies = computed(() => list(data.value?.companies));
const deals = computed(() => list(data.value?.deals));
const docs = computed(() => list(data.value?.erp_docs));
const nextItems = computed(() => list(data.value?.next_action));
const showPath = computed(() => access.value.crm || access.value.erp);

const me = computed(() => ({
  id: props.contact.id,
  name: props.contact.name,
  phone_number: props.contact.phone_number,
}));

const lastSeen = computed(() => {
  const at = props.contact.last_activity_at;
  if (!at) return '';
  const date = new Date(typeof at === 'number' ? at * 1000 : at);
  return t('OUTSIDER_AGENDA.PANEL.LAST_ACTIVITY', {
    date: date.toLocaleString('pt-BR', {
      day: '2-digit',
      month: '2-digit',
      hour: '2-digit',
      minute: '2-digit',
    }),
  });
});

const load = async () => {
  const id = props.contact.id;
  if (!id) return;
  sequence += 1;
  const mine = sequence;
  try {
    const response = await AgendaAPI.person(id, { brief: 1 });
    if (mine === sequence) data.value = response.data;
  } catch {
    // sem acesso a Contatos ou falha: fica só com os dados do contato
    if (mine === sequence) data.value = null;
  }
};

watch(
  () => props.contact.id,
  (value, old) => {
    if (value === old) return;
    data.value = null;
    load();
  },
  { immediate: true }
);
watch(() => contactLog.version, load);

const callPerson = () =>
  actions.call(props.contact.phone_number, {
    contact: me.value,
    deals: deals.value,
  });

const schedule = () => openSchedule({ contact: me.value, deals: deals.value });

// o negócio fica na aba CRM da conversa: abre a aba (e o "novo negócio" quando ainda não há um)
const openDeals = () => {
  if (!deals.value.length) crmState.pendingCreate = props.contact.id;
  emitter.emit(OPEN_CRM_TAB_EVENT);
};
</script>

<template>
  <div class="flex flex-col gap-4 px-4 pt-3 pb-4">
    <div
      class="flex flex-col gap-2 p-3 rounded-xl bg-n-solid-2 outline outline-1 -outline-offset-1 outline-n-container"
    >
      <div class="flex items-center justify-between gap-2">
        <span class="flex flex-col min-w-0">
          <span
            class="text-xs font-medium tracking-wide uppercase text-n-slate-11"
          >
            {{ t('OUTSIDER_AGENDA.PERSON.DATA') }}
          </span>
          <span v-if="lastSeen" class="text-xs truncate text-n-slate-10">
            {{ lastSeen }}
          </span>
        </span>
        <span class="flex items-center gap-1 shrink-0">
          <Button
            xs
            slate
            outline
            icon="i-lucide-pencil"
            :label="t('OUTSIDER_AGENDA.PANEL.EDIT')"
            @click="editing = true"
          />
          <router-link
            v-if="contact.id"
            v-slot="{ navigate }"
            :to="actions.personRoute(contact.id)"
            custom
          >
            <Button
              xs
              slate
              ghost
              icon="i-lucide-chevron-right"
              trailing-icon
              :label="t('OUTSIDER_AGENDA.PANEL.OPEN')"
              :title="t('OUTSIDER_AGENDA.PANEL.OPEN_HINT')"
              @click="navigate"
            />
          </router-link>
        </span>
      </div>
      <div class="flex flex-col -mx-2">
        <CopyField
          inline
          :label="t('OUTSIDER_AGENDA.PERSON.PHONE')"
          :value="formatPhone(contact.phone_number)"
        />
        <CopyField
          inline
          :label="t('OUTSIDER_AGENDA.PERSON.EMAIL')"
          :value="contact.email"
        />
        <CopyField
          inline
          :label="t('OUTSIDER_AGENDA.PERSON.JOB')"
          :value="contact.custom_attributes?.cargo"
        />
        <CopyField
          v-if="data?.responsible"
          inline
          :label="t('OUTSIDER_AGENDA.PERSON.RESPONSIBLE')"
          :value="data.responsible.name"
        />
        <div
          v-if="data?.labels?.length"
          class="flex items-center justify-between gap-3 px-2 py-1.5"
        >
          <span class="text-xs text-n-slate-11">
            {{ t('OUTSIDER_AGENDA.PERSON.LABELS') }}
          </span>
          <span class="flex flex-wrap justify-end gap-1">
            <span
              v-for="label in data.labels"
              :key="label"
              class="px-2 py-0.5 text-xs rounded-md bg-n-alpha-2 text-n-slate-11"
            >
              {{ label }}
            </span>
          </span>
        </div>
      </div>
      <div class="flex flex-wrap items-center gap-1.5">
        <Button
          v-if="contact.phone_number && access.voice"
          sm
          teal
          icon="i-lucide-phone-outgoing"
          :label="t('OUTSIDER_AGENDA.ACTIONS.CALL')"
          @click="callPerson"
        />
        <Button
          v-if="access.crm"
          sm
          slate
          faded
          icon="i-lucide-calendar-plus"
          :label="t('OUTSIDER_AGENDA.SCHEDULE')"
          @click="schedule"
        />
        <Button
          v-if="crmState.access.enabled"
          sm
          slate
          faded
          icon="i-lucide-handshake"
          :label="t('OUTSIDER_AGENDA.PANEL.DEAL')"
          @click="openDeals"
        />
        <Button
          v-if="contact.phone_number"
          sm
          slate
          faded
          icon="i-lucide-bell-ring"
          :title="t('OUTSIDER_AGENDA.ACTIONS.NOTICE')"
          @click="askWhatsappNotice(me)"
        />
      </div>
    </div>

    <template v-if="data && showPath">
      <section>
        <StepTitle :number="1" :title="t('OUTSIDER_AGENDA.NEXT.TITLE')" />
        <NextActions
          compact
          :items="nextItems"
          :error="errorOf(data.next_action)"
          :fallback-contact="me"
        />
      </section>
      <section>
        <StepTitle :number="2" :title="t('OUTSIDER_AGENDA.PROGRESS.TITLE')" />
        <InProgressList
          compact
          :deals="deals"
          :docs="docs"
          :error="errorOf(data.erp_docs)"
          @open-deal="openDeals"
        />
      </section>
    </template>

    <section v-if="access.erp && companies.length" class="flex flex-col gap-2">
      <span class="text-xs font-medium tracking-wide uppercase text-n-slate-11">
        {{ t('OUTSIDER_AGENDA.COMPANY.CARD_TITLE') }}
      </span>
      <CompanyCard :link="companies[0]" :from="me" />
    </section>

    <EditContact
      v-if="contact.id"
      :show="editing"
      :contact="contact"
      @cancel="editing = false"
    />
  </div>
</template>
