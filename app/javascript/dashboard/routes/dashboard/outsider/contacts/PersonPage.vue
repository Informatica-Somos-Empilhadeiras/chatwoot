<script setup>
// OUTSIDER (Contatos > Pessoas): a página de uma pessoa. Os dados do contato são o bloco principal, no topo, e cada dado
// se copia com um clique; Editar contato abre o formulário do Chatwoot. Ações: Ligar (abre o Registrar quando a ligação
// acaba), Avisar no WhatsApp (mensagem pronta que a pessoa confere e envia), Abrir conversa (abre, reabre ou cria) e
// Agendar. Embaixo, o caminho: 1 Próxima ação, 2 Em andamento, 3 Últimos contatos; ao lado, a empresa do ERP com
// "Ver empresa". O cadastro completo do Chatwoot (notas, histórico, mesclar, apagar) continua a um clique.
import { ref, computed, watch, onMounted } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute } from 'vue-router';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import AgendaAPI from 'dashboard/api/outsider/agenda';
import ContactAPI from 'dashboard/api/contacts';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import EditContact from 'dashboard/routes/dashboard/conversation/contact/EditContact.vue';
import CopyField from './parts/CopyField.vue';
import StepTitle from './parts/StepTitle.vue';
import NextActions from './parts/NextActions.vue';
import InProgressList from './parts/InProgressList.vue';
import RecentList from './parts/RecentList.vue';
import CompanyCard from './parts/CompanyCard.vue';
import { formatPhone } from '../voice/format';
import { companyName } from '../erp/erpStore';
import {
  contactLog,
  conversationPath,
  dayLabel,
  openSchedule,
  timeLabel,
} from '../agenda/contactLog';
import {
  askWhatsappNotice,
  PEOPLE_ROUTE,
  useContactActions,
} from '../agenda/contactActions';

const { t } = useI18n();
const route = useRoute();
const store = useStore();
const actions = useContactActions();
const contactGetter = useMapGetter('contacts/getContact');
const inboxGetter = useMapGetter('inboxes/getInbox');

const TABS = ['summary', 'conversations', 'calls', 'deals'];
const tab = ref('summary');
const loading = ref(true);
const notFound = ref(false);
const data = ref(null);
const conversations = ref(null);
const editing = ref(false);
let sequence = 0;

const contactId = computed(() => Number(route.params.contactId));
const contact = computed(() => data.value?.contact || {});
const storeContact = computed(() => contactGetter.value(contactId.value));

const list = value => (Array.isArray(value) ? value : []);
const errorOf = value => (Array.isArray(value) ? '' : value?.error || '');

const companies = computed(() => list(data.value?.companies));
const deals = computed(() => list(data.value?.deals));
const docs = computed(() => list(data.value?.erp_docs));
const recent = computed(() => list(data.value?.recent));
const nextItems = computed(() => list(data.value?.next_action));
const access = computed(() => data.value?.access || {});

const phoneText = computed(() => formatPhone(contact.value.phone_number));

const subtitle = computed(() => {
  const created = contact.value.created_at
    ? t('OUTSIDER_AGENDA.PERSON.CREATED', {
        date: new Date(contact.value.created_at).toLocaleDateString('pt-BR', {
          month: '2-digit',
          year: 'numeric',
        }),
      })
    : '';
  const conversation = data.value?.conversation;
  const chat = conversation
    ? t(
        `OUTSIDER_AGENDA.PERSON.CONVERSATION_${String(conversation.status).toUpperCase()}`,
        { inbox: conversation.inbox || '' }
      )
    : t('OUTSIDER_AGENDA.PERSON.NO_CONVERSATION');
  return [t('OUTSIDER_AGENDA.PERSON.KIND'), created, chat]
    .filter(Boolean)
    .join(' · ');
});

const lastContact = computed(() => {
  const event = recent.value[0];
  if (!event) return '—';
  const kind = t(`OUTSIDER_AGENDA.RECENT.KINDS.${event.type.toUpperCase()}`);
  return `${dayLabel(t, event.at)} ${timeLabel(event.at)} · ${kind}`;
});

const me = computed(() => ({
  id: contact.value.id,
  name: contact.value.name,
  phone_number: contact.value.phone_number,
}));

const load = async ({ silent = false } = {}) => {
  sequence += 1;
  const mine = sequence;
  if (!silent) loading.value = true;
  try {
    const response = await AgendaAPI.person(contactId.value);
    if (mine !== sequence) return;
    data.value = response.data;
    notFound.value = false;
  } catch (error) {
    if (mine === sequence) notFound.value = error?.response?.status === 404;
  } finally {
    if (mine === sequence) loading.value = false;
  }
};

const loadConversations = async () => {
  try {
    const { data: payload } = await ContactAPI.getConversations(
      contactId.value
    );
    conversations.value = payload.payload || [];
  } catch {
    conversations.value = [];
  }
};

watch(tab, value => {
  if (value === 'conversations' && conversations.value === null)
    loadConversations();
});

watch(contactId, () => {
  tab.value = 'summary';
  conversations.value = null;
  data.value = null;
  load();
  store.dispatch('contacts/show', { id: contactId.value });
});

// contato registrado (aqui ou no Registrar que abriu depois da ligação): a página acompanha
watch(
  () => contactLog.version,
  () => load({ silent: true })
);

onMounted(() => {
  load();
  store.dispatch('contacts/show', { id: contactId.value });
});

const callPerson = () =>
  actions.call(contact.value.phone_number, {
    contact: me.value,
    deals: deals.value,
  });

const schedule = () =>
  openSchedule({
    contact: me.value,
    deals: deals.value,
    client: companies.value[0]
      ? {
          empresa: companies.value[0].empresa,
          codigo: companies.value[0].codigo,
          nome: companies.value[0].nome,
        }
      : null,
  });

const closeEdit = () => {
  editing.value = false;
  load({ silent: true });
};

const conversationLine = conversation => {
  const last = conversation.messages?.[conversation.messages.length - 1];
  return last?.content ? String(last.content).slice(0, 140) : '';
};
const inboxName = conversation =>
  inboxGetter.value(conversation.inbox_id)?.name || '';
const conversationWhen = conversation => {
  const at = conversation.last_activity_at
    ? new Date(conversation.last_activity_at * 1000).toISOString()
    : null;
  return [dayLabel(t, at), timeLabel(at)].filter(Boolean).join(' ');
};

const callEvents = computed(() =>
  recent.value.filter(event => ['call', 'log'].includes(event.type))
);
</script>

<template>
  <section class="flex w-full h-full overflow-hidden bg-n-surface-1">
    <main class="flex-1 px-6 overflow-y-auto">
      <div class="w-full max-w-6xl pt-6 pb-10 mx-auto">
        <nav class="flex items-center gap-1 mb-3 text-xs text-n-slate-11">
          <span>{{ t('OUTSIDER_AGENDA.PEOPLE.SECTION') }}</span>
          <span>·</span>
          <router-link
            :to="{ name: PEOPLE_ROUTE, params: route.params }"
            class="hover:underline"
          >
            {{ t('OUTSIDER_AGENDA.PEOPLE.TITLE') }}
          </router-link>
          <template v-if="contact.name">
            <span>·</span>
            <span class="truncate text-n-slate-12">{{ contact.name }}</span>
          </template>
        </nav>

        <div v-if="loading && !data" class="flex justify-center p-10">
          <Spinner class="text-n-slate-10" />
        </div>
        <div
          v-else-if="!data"
          class="flex flex-col items-center gap-3 p-10 text-center rounded-xl bg-n-alpha-1"
        >
          <Icon icon="i-lucide-user-x" class="size-10 text-n-slate-9" />
          <p class="max-w-md mb-0 text-sm text-n-slate-11">
            {{
              notFound
                ? t('OUTSIDER_AGENDA.PERSON.NOT_FOUND')
                : t('OUTSIDER_AGENDA.PERSON.FAILED')
            }}
          </p>
        </div>

        <template v-else>
          <!-- dados do contato: o bloco principal -->
          <div
            class="flex flex-col gap-4 p-5 mb-5 rounded-xl bg-n-solid-2 outline outline-1 -outline-offset-1 outline-n-container"
          >
            <div class="flex flex-wrap items-center gap-4">
              <Avatar
                :name="contact.name || '?'"
                :src="contact.thumbnail || ''"
                :size="56"
                rounded-full
              />
              <div class="flex flex-col flex-1 min-w-[12rem] gap-0.5">
                <h1 class="mb-0 text-xl font-medium text-n-slate-12">
                  {{ contact.name }}
                </h1>
                <span class="text-sm text-n-slate-11">{{ subtitle }}</span>
              </div>
              <div class="flex flex-wrap items-center gap-2">
                <Button
                  v-if="contact.phone_number && access.voice"
                  teal
                  icon="i-lucide-phone-outgoing"
                  :label="t('OUTSIDER_AGENDA.ACTIONS.CALL')"
                  @click="callPerson"
                />
                <Button
                  v-if="contact.phone_number"
                  slate
                  faded
                  icon="i-lucide-bell-ring"
                  :label="t('OUTSIDER_AGENDA.ACTIONS.NOTICE')"
                  :title="t('OUTSIDER_AGENDA.NOTICE.HINT')"
                  @click="askWhatsappNotice(me)"
                />
                <Button
                  slate
                  faded
                  icon="i-lucide-message-circle"
                  :label="t('OUTSIDER_AGENDA.ACTIONS.OPEN_CONVERSATION')"
                  @click="actions.openConversation(me)"
                />
                <Button
                  v-if="access.crm"
                  slate
                  faded
                  icon="i-lucide-calendar-plus"
                  :label="t('OUTSIDER_AGENDA.SCHEDULE')"
                  @click="schedule"
                />
                <Button
                  slate
                  outline
                  icon="i-lucide-pencil"
                  :label="t('OUTSIDER_AGENDA.ACTIONS.EDIT_CONTACT')"
                  :disabled="!storeContact?.id"
                  @click="editing = true"
                />
                <router-link
                  v-slot="{ navigate }"
                  :to="{
                    name: 'contacts_edit',
                    params: { accountId: route.params.accountId, contactId },
                  }"
                  custom
                >
                  <Button
                    slate
                    ghost
                    icon="i-lucide-ellipsis"
                    :title="t('OUTSIDER_AGENDA.PERSON.FULL_RECORD')"
                    @click="navigate"
                  />
                </router-link>
              </div>
            </div>

            <div>
              <div class="flex items-center justify-between mb-1">
                <span
                  class="text-xs font-medium tracking-wide uppercase text-n-slate-11"
                >
                  {{ t('OUTSIDER_AGENDA.PERSON.DATA') }}
                </span>
                <span class="text-xs text-n-slate-10">
                  {{ t('OUTSIDER_AGENDA.PERSON.COPY_HINT') }}
                </span>
              </div>
              <div class="grid gap-x-6 gap-y-1 sm:grid-cols-2 lg:grid-cols-4">
                <CopyField
                  :label="t('OUTSIDER_AGENDA.PERSON.PHONE')"
                  :value="phoneText"
                />
                <CopyField
                  :label="t('OUTSIDER_AGENDA.PERSON.EMAIL')"
                  :value="contact.email"
                />
                <CopyField
                  :label="t('OUTSIDER_AGENDA.PERSON.JOB')"
                  :value="contact.job_title"
                />
                <CopyField
                  :label="t('OUTSIDER_AGENDA.PERSON.COMPANY')"
                  :value="companies[0]?.nome || contact.company_name"
                >
                  <span class="truncate">
                    {{ companies[0]?.nome || contact.company_name || '—' }}
                  </span>
                  <template v-if="companies[0]" #after>
                    <router-link
                      v-slot="{ navigate }"
                      :to="
                        actions.companyRoute(
                          companies[0].empresa,
                          companies[0].codigo,
                          me
                        )
                      "
                      custom
                    >
                      <Button
                        xs
                        teal
                        faded
                        icon="i-lucide-arrow-right"
                        trailing-icon
                        class="self-start mt-1"
                        :label="t('OUTSIDER_AGENDA.ACTIONS.SEE_COMPANY')"
                        @click.stop="navigate"
                      />
                    </router-link>
                  </template>
                </CopyField>
                <CopyField
                  :label="t('OUTSIDER_AGENDA.PERSON.RESPONSIBLE')"
                  :value="data.responsible?.name"
                />
                <div class="flex flex-col gap-1 px-2 py-1.5 -mx-2 min-w-0">
                  <span class="text-xs text-n-slate-11">
                    {{ t('OUTSIDER_AGENDA.PERSON.LABELS') }}
                  </span>
                  <span class="flex flex-wrap gap-1">
                    <span
                      v-for="label in data.labels"
                      :key="label"
                      class="px-2 py-0.5 text-xs rounded-md bg-n-alpha-2 text-n-slate-11"
                    >
                      {{ label }}
                    </span>
                    <span v-if="!data.labels?.length" class="text-sm">—</span>
                  </span>
                </div>
                <CopyField
                  :label="t('OUTSIDER_AGENDA.PERSON.CITY')"
                  :value="contact.city"
                />
                <div class="flex flex-col gap-0.5 px-2 py-1.5 -mx-2 min-w-0">
                  <span class="text-xs text-n-slate-11">
                    {{ t('OUTSIDER_AGENDA.PERSON.LAST_CONTACT') }}
                  </span>
                  <span class="text-sm truncate text-n-slate-12">
                    {{ lastContact }}
                  </span>
                </div>
              </div>
              <div
                v-if="companies.length > 1"
                class="flex flex-wrap items-center gap-2 mt-2 text-xs text-n-slate-11"
              >
                {{ t('OUTSIDER_AGENDA.PERSON.OTHER_COMPANIES') }}
                <router-link
                  v-for="link in companies.slice(1)"
                  :key="`${link.empresa}:${link.codigo}`"
                  :to="actions.companyRoute(link.empresa, link.codigo, me)"
                  class="inline-flex items-center gap-1 px-2 py-0.5 rounded-md bg-n-teal-3 text-n-teal-11 hover:underline"
                >
                  <Icon icon="i-lucide-building-2" class="size-3.5" />
                  {{ link.nome }} · {{ companyName(link.empresa) }}
                </router-link>
              </div>
            </div>
          </div>

          <div
            class="flex items-center gap-1 mb-4 border-b border-n-weak"
            role="tablist"
          >
            <button
              v-for="key in TABS"
              :key="key"
              type="button"
              role="tab"
              class="px-3 py-2 -mb-px text-sm border-b-2"
              :class="
                tab === key
                  ? 'border-n-slate-12 text-n-slate-12 font-medium'
                  : 'border-transparent text-n-slate-11 hover:text-n-slate-12'
              "
              :aria-selected="tab === key"
              @click="tab = key"
            >
              {{ t(`OUTSIDER_AGENDA.PERSON.TABS.${key.toUpperCase()}`) }}
            </button>
          </div>

          <!-- Resumo: o caminho 1, 2, 3 e a empresa ao lado -->
          <div
            v-if="tab === 'summary'"
            class="grid gap-5 lg:grid-cols-[minmax(0,1fr)_21rem]"
          >
            <div class="flex flex-col gap-5 min-w-0">
              <section v-if="access.crm || access.erp">
                <StepTitle
                  :number="1"
                  :title="t('OUTSIDER_AGENDA.NEXT.TITLE')"
                  :hint="t('OUTSIDER_AGENDA.NEXT.HINT_PERSON')"
                />
                <NextActions
                  :items="nextItems"
                  :error="errorOf(data.next_action)"
                  :fallback-contact="me"
                />
              </section>
              <section v-if="access.crm || access.erp">
                <StepTitle
                  :number="2"
                  :title="t('OUTSIDER_AGENDA.PROGRESS.TITLE')"
                  :hint="t('OUTSIDER_AGENDA.PROGRESS.HINT_PERSON')"
                />
                <InProgressList
                  :deals="deals"
                  :docs="docs"
                  :error="errorOf(data.erp_docs)"
                />
              </section>
              <section>
                <StepTitle
                  :number="access.crm || access.erp ? 3 : 1"
                  :title="t('OUTSIDER_AGENDA.RECENT.TITLE')"
                  :hint="t('OUTSIDER_AGENDA.RECENT.HINT_PERSON')"
                />
                <RecentList :events="recent" :limit="8" />
              </section>
            </div>
            <aside class="flex flex-col gap-3">
              <span
                class="text-xs font-medium tracking-wide uppercase text-n-slate-11"
              >
                {{ t('OUTSIDER_AGENDA.COMPANY.CARD_TITLE') }}
              </span>
              <template v-if="access.erp && companies.length">
                <CompanyCard
                  v-for="link in companies.slice(0, 2)"
                  :key="`${link.empresa}:${link.codigo}`"
                  :link="link"
                  :from="me"
                />
              </template>
              <div
                v-else
                class="flex flex-col gap-1 p-3 text-sm rounded-xl bg-n-alpha-1 text-n-slate-11"
              >
                <span class="font-medium text-n-slate-12">
                  {{
                    contact.company_name || t('OUTSIDER_AGENDA.COMPANY.NONE')
                  }}
                </span>
                <span class="text-xs">
                  {{ t('OUTSIDER_AGENDA.COMPANY.NONE_HINT') }}
                </span>
              </div>
            </aside>
          </div>

          <!-- Conversas -->
          <div v-else-if="tab === 'conversations'">
            <div v-if="conversations === null" class="flex justify-center p-8">
              <Spinner class="text-n-slate-10" />
            </div>
            <div
              v-else-if="!conversations.length"
              class="px-4 py-3 text-sm rounded-xl text-n-slate-11 bg-n-alpha-1"
            >
              {{ t('OUTSIDER_AGENDA.PERSON.NO_CONVERSATIONS') }}
            </div>
            <ul
              v-else
              class="flex flex-col mb-0 overflow-hidden list-none divide-y rounded-xl bg-n-solid-2 outline outline-1 -outline-offset-1 outline-n-container divide-n-weak"
            >
              <li v-for="conversation in conversations" :key="conversation.id">
                <router-link
                  :to="
                    conversationPath(route.params.accountId, conversation.id)
                  "
                  class="flex items-center gap-3 px-4 py-3 hover:bg-n-alpha-1"
                >
                  <Icon
                    icon="i-lucide-message-circle"
                    class="size-4 shrink-0 text-n-slate-10"
                  />
                  <div class="flex flex-col flex-1 min-w-0">
                    <span class="text-sm text-n-slate-12">
                      #{{ conversation.id }} · {{ inboxName(conversation) }}
                      <span class="ml-1 text-xs text-n-slate-10">
                        {{ conversationWhen(conversation) }}
                      </span>
                    </span>
                    <span class="text-xs truncate text-n-slate-11">
                      {{ conversationLine(conversation) }}
                    </span>
                  </div>
                  <span
                    class="px-2 py-0.5 text-xs rounded-full shrink-0 bg-n-alpha-2 text-n-slate-11"
                  >
                    {{
                      t(
                        `OUTSIDER_AGENDA.PERSON.STATUS.${String(conversation.status).toUpperCase()}`
                      )
                    }}
                  </span>
                </router-link>
              </li>
            </ul>
          </div>

          <!-- Ligações e registros -->
          <RecentList
            v-else-if="tab === 'calls'"
            :events="callEvents"
            :limit="50"
          />

          <!-- Negócios -->
          <InProgressList
            v-else
            :deals="deals"
            :error="errorOf(data.deals)"
            :empty-text="t('OUTSIDER_AGENDA.PERSON.NO_DEALS')"
          />
        </template>
      </div>
    </main>
    <EditContact
      v-if="storeContact?.id"
      :show="editing"
      :contact="storeContact"
      @cancel="closeEdit"
    />
  </section>
</template>
