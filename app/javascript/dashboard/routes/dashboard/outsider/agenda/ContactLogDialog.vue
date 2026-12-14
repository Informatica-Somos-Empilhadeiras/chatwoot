<script setup>
// OUTSIDER (Agenda): "Registrar este contato" (depois de ligar, ou pelo botão Registrar) e "Agendar retorno". Como foi,
// observação e o próximo retorno; com o follow-up do ERP e a chave "Gravar follow-ups no ERP" ligada na unidade, conclui
// lá e cria o próximo (Outsider::Crm::ContactRecorder). Montada uma vez em OutsiderGlobal.vue; abre por contactLog.js.
import { ref, computed, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import AgendaAPI from 'dashboard/api/outsider/agenda';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { crmState } from '../crm/crmStore';
import { formatDuration, formatPhone } from '../voice/format';
import {
  contactLog,
  contactLogged,
  watchCallEnd,
  docIcon,
  docLabel,
  docTone,
  dateInput,
  shortDate,
  weekdayDate,
  dayLabel,
} from './contactLog';

const { t, te } = useI18n();
const store = useStore();
const agents = useMapGetter('agents/getAgents');
const currentUser = useMapGetter('getCurrentUser');

const RESULTS = [
  'answered',
  'no_answer',
  'voicemail',
  'callback',
  'not_interested',
  'wrong_number',
  'whatsapp',
];
// sem retorno por padrão: o cliente não quer ou o número está errado
const NO_RETURN = ['not_interested', 'wrong_number'];

const dialogRef = ref(null);
const request = ref(null);
const result = ref('answered');
const note = ref('');
const nextChoice = ref('d1');
const nextDate = ref(dateInput(1, { workday: true }));
const nextTime = ref('09:00');
const assigneeId = ref('');
const concludeErp = ref(true);
const dealId = ref('');
const saving = ref(false);
// Agendar sem contato (Agenda): busca da pessoa
const search = ref('');
const found = ref([]);
const picked = ref(null);
let searchTimer = null;

watchCallEnd();

const schedule = computed(() => request.value?.mode === 'schedule');
const contact = computed(() => picked.value || request.value?.contact || null);
const erp = computed(() => request.value?.erp || null);
const canWriteErp = computed(
  () => !schedule.value && !!erp.value?.sequencia && !!request.value?.canWrite
);
const manager = computed(
  () =>
    crmState.access.administrator ||
    (crmState.access.units || []).some(unit => unit.role === 'manager')
);
const deals = computed(() => request.value?.deals || []);
const opportunity = computed(() => {
  if (request.value?.opportunity) return request.value.opportunity;
  return deals.value.find(deal => String(deal.id) === String(dealId.value));
});

const CHOICES = [
  { key: 'd1', offset: 1 },
  { key: 'd2', offset: 2 },
  { key: 'd3', offset: 3 },
  { key: 'd7', offset: 7 },
];
const choiceDate = choice =>
  dateInput(choice.offset, { workday: choice.key !== 'd7' });
const choices = computed(() => [
  ...CHOICES.map(choice => {
    const date = choiceDate(choice);
    const label =
      choice.key === 'd3'
        ? weekdayDate(date)
            .replace(/-feira/, '')
            .replace(/^./, c => c.toUpperCase())
        : t(`OUTSIDER_AGENDA.LOG.NEXT_${choice.key.toUpperCase()}`);
    return { key: choice.key, date, label };
  }),
  ...(schedule.value
    ? []
    : [{ key: 'none', label: t('OUTSIDER_AGENDA.LOG.NEXT_NONE') }]),
]);
const hasNext = computed(() => nextChoice.value !== 'none' && !!nextDate.value);

const pickChoice = choice => {
  nextChoice.value = choice.key;
  if (choice.date) nextDate.value = choice.date;
};

watch(result, value => {
  if (NO_RETURN.includes(value)) nextChoice.value = 'none';
  else if (nextChoice.value === 'none') pickChoice(choices.value[0]);
});

const assigneeOptions = computed(() => {
  const me = currentUser.value;
  const list = manager.value ? agents.value : [];
  const people = list.some(agent => agent.id === me?.id)
    ? list
    : [{ id: me?.id, name: me?.name }, ...list];
  return people.filter(person => person.id);
});

const callLine = computed(() => {
  const call = request.value?.call;
  if (!call) return '';
  const who =
    contact.value?.name ||
    request.value?.client?.nome ||
    formatPhone(call.number);
  if (!call.answered)
    return t('OUTSIDER_AGENDA.LOG.CALL_NOT_ANSWERED', { who });
  return t('OUTSIDER_AGENDA.LOG.CALL_LINE', {
    who,
    time: formatDuration(call.talkSeconds),
  });
});

const subtitle = computed(() => {
  if (callLine.value) return callLine.value;
  const name = contact.value?.name || request.value?.client?.nome;
  return name ? t('OUTSIDER_AGENDA.LOG.WITH', { name }) : '';
});

// o que a pessoa está concluindo: o documento do ERP, a tarefa ou o negócio
const docCard = computed(() => {
  const item = request.value;
  if (!item) return null;
  if (item.doc?.kind) {
    const parts = [];
    if (item.erp?.sequencia && item.followupSince)
      parts.push(
        t('OUTSIDER_AGENDA.LOG.ERP_OPEN_SINCE', {
          date: dayLabel(t, item.followupSince),
        })
      );
    if (item.opportunity?.code)
      parts.push(
        t('OUTSIDER_AGENDA.LOG.DEAL_REF', { code: item.opportunity.code })
      );
    return {
      icon: docIcon(item.doc.kind),
      tone: docTone(item.doc.kind),
      title: docLabel(t, item.doc.kind, item.doc.numero),
      status: item.docStatus || '',
      line: parts.join(' · '),
    };
  }
  if (item.taskTitle || item.opportunity) {
    return {
      icon: item.taskTitle ? 'i-lucide-list-checks' : 'i-lucide-handshake',
      tone: 'bg-n-alpha-2 text-n-slate-11',
      title: item.taskTitle || item.opportunity.title,
      status: '',
      line: item.opportunity
        ? `${item.opportunity.code || ''} · ${item.opportunity.title || ''}`
        : '',
    };
  }
  return null;
});

const destination = computed(() => {
  if (canWriteErp.value && concludeErp.value)
    return t(
      hasNext.value
        ? 'OUTSIDER_AGENDA.LOG.GOES_ERP_NEXT'
        : 'OUTSIDER_AGENDA.LOG.GOES_ERP'
    );
  if (opportunity.value?.code)
    return t('OUTSIDER_AGENDA.LOG.GOES_DEAL', {
      code: opportunity.value.code,
    });
  return t('OUTSIDER_AGENDA.LOG.GOES_CONTACT');
});

const confirmLabel = computed(() => {
  if (schedule.value) return t('OUTSIDER_AGENDA.LOG.SCHEDULE');
  return hasNext.value
    ? t('OUTSIDER_AGENDA.LOG.CONFIRM_NEXT')
    : t('OUTSIDER_AGENDA.LOG.CONFIRM');
});

const canSave = computed(() => {
  if (saving.value) return false;
  if (schedule.value)
    return (
      (!!contact.value || !!request.value?.client) &&
      hasNext.value &&
      !!nextTime.value
    );
  return !!contact.value || !!request.value?.client || !!opportunity.value;
});

const reset = value => {
  request.value = value;
  picked.value = null;
  search.value = '';
  found.value = [];
  note.value = value.note || '';
  result.value = value.call && !value.call.answered ? 'no_answer' : 'answered';
  dealId.value = '';
  concludeErp.value = true;
  assigneeId.value = currentUser.value?.id || '';
  nextTime.value = '09:00';
  pickChoice(choices.value[value.call && !value.call.answered ? 0 : 1]);
  saving.value = false;
};

watch(
  () => contactLog.request,
  value => {
    if (!value) return;
    contactLog.request = null;
    if (!agents.value.length) store.dispatch('agents/get');
    reset(value);
    dialogRef.value?.open();
  }
);

const searchPeople = () => {
  clearTimeout(searchTimer);
  const q = search.value.trim();
  if (q.length < 2) {
    found.value = [];
    return;
  }
  searchTimer = setTimeout(async () => {
    try {
      const { data } = await AgendaAPI.people({ q, filter: 'all', page: 1 });
      found.value = data.payload.slice(0, 6);
    } catch {
      found.value = [];
    }
  }, 300);
};

const nextAt = () => {
  if (!hasNext.value) return null;
  const date = new Date(`${nextDate.value}T${nextTime.value || '09:00'}:00`);
  return Number.isNaN(date.getTime()) ? null : date.toISOString();
};

const payload = () => {
  const item = request.value;
  const at = nextAt();
  const subject = schedule.value ? note.value.trim() : '';
  return {
    contact_id: contact.value?.id || undefined,
    opportunity_id: opportunity.value?.id || undefined,
    task_id: item.taskId || undefined,
    callback_log_id: item.callbackLogId || undefined,
    call_id: item.callId || undefined,
    result: schedule.value ? 'scheduled' : result.value,
    note: note.value.trim() || undefined,
    conclude_erp: canWriteErp.value && concludeErp.value,
    erp: item.erp || undefined,
    next: at
      ? {
          at,
          note: subject || undefined,
          assignee_id: assigneeId.value || undefined,
        }
      : undefined,
  };
};

const save = async () => {
  if (!canSave.value) return;
  saving.value = true;
  try {
    const { data } = await AgendaAPI.recordContact(payload());
    if (data.erp_status === 'failed') {
      const key = `OUTSIDER_AGENDA.LOG.ERP_ERRORS.${String(data.erp_message || '').toUpperCase()}`;
      useAlert(
        t('OUTSIDER_AGENDA.LOG.SAVED_ERP_FAILED', {
          reason: te(key) ? t(key) : data.erp_message || '',
        })
      );
    } else {
      useAlert(
        t(
          schedule.value
            ? 'OUTSIDER_AGENDA.LOG.SCHEDULED'
            : 'OUTSIDER_AGENDA.LOG.SAVED'
        )
      );
    }
    contactLogged();
    dialogRef.value?.close();
  } catch (error) {
    useAlert(
      error?.response?.data?.error === 'forbidden'
        ? t('OUTSIDER_AGENDA.LOG.FORBIDDEN')
        : t('OUTSIDER_AGENDA.LOG.SAVE_FAILED')
    );
  } finally {
    saving.value = false;
  }
};

const chip = active =>
  active
    ? 'bg-n-slate-12 text-n-slate-1 outline-n-slate-12'
    : 'bg-n-solid-1 text-n-slate-12 outline-n-weak hover:bg-n-alpha-2';
</script>

<template>
  <Dialog
    ref="dialogRef"
    width="2xl"
    position="top"
    :title="
      schedule
        ? t('OUTSIDER_AGENDA.LOG.TITLE_SCHEDULE')
        : t('OUTSIDER_AGENDA.LOG.TITLE')
    "
    @confirm="save"
  >
    <template #description>
      <p
        v-if="subtitle"
        class="flex items-center gap-1.5 mb-0 text-sm text-n-slate-11"
      >
        <Icon
          :icon="request?.call ? 'i-lucide-phone-call' : 'i-lucide-user'"
          class="size-4 shrink-0"
          :class="request?.call?.answered ? 'text-n-teal-11' : ''"
        />
        <span class="truncate">{{ subtitle }}</span>
      </p>
    </template>

    <div v-if="request" class="flex flex-col gap-5">
      <div
        v-if="docCard"
        class="flex items-start gap-3 px-4 py-3 rounded-xl bg-n-alpha-2"
      >
        <span
          class="flex items-center justify-center rounded-lg size-8 shrink-0"
          :class="docCard.tone"
        >
          <Icon :icon="docCard.icon" class="size-4" />
        </span>
        <div class="flex flex-col min-w-0 gap-0.5">
          <span class="flex items-center gap-2 text-sm text-n-slate-12">
            <span class="truncate">{{ docCard.title }}</span>
            <span
              v-if="docCard.status"
              class="px-1.5 py-0.5 text-[11px] font-medium rounded bg-n-amber-3 text-n-amber-11"
            >
              {{ docCard.status }}
            </span>
          </span>
          <span v-if="docCard.line" class="text-xs text-n-slate-11">
            {{ docCard.line }}
          </span>
        </div>
      </div>

      <!-- Agendar sem pessoa (Agenda): escolher a pessoa -->
      <div
        v-if="schedule && !request.contact && !request.client"
        class="flex flex-col gap-2"
      >
        <span
          class="text-xs font-medium tracking-wide uppercase text-n-slate-11"
        >
          {{ t('OUTSIDER_AGENDA.LOG.WHO') }}
        </span>
        <div
          v-if="picked"
          class="flex items-center justify-between gap-2 px-3 py-2 text-sm rounded-lg bg-n-alpha-2"
        >
          <span class="truncate text-n-slate-12">
            {{ picked.name }}
            <span class="text-n-slate-11">
              · {{ formatPhone(picked.phone_number) }}
            </span>
          </span>
          <Button
            type="button"
            icon="i-lucide-x"
            xs
            ghost
            slate
            @click="picked = null"
          />
        </div>
        <template v-else>
          <input
            v-model="search"
            type="search"
            class="w-full px-3 py-2 mb-0 text-sm rounded-lg bg-n-solid-1 outline outline-1 -outline-offset-1 outline-n-weak"
            :placeholder="t('OUTSIDER_AGENDA.LOG.WHO_PLACEHOLDER')"
            @input="searchPeople"
          />
          <ul v-if="found.length" class="flex flex-col mb-0 list-none">
            <li v-for="person in found" :key="person.id">
              <button
                type="button"
                class="flex items-center justify-between w-full gap-2 px-3 py-1.5 text-sm text-left rounded-lg hover:bg-n-alpha-2"
                @click="picked = person"
              >
                <span class="truncate text-n-slate-12">{{ person.name }}</span>
                <span class="text-xs text-n-slate-11">
                  {{ person.company?.nome || formatPhone(person.phone_number) }}
                </span>
              </button>
            </li>
          </ul>
        </template>
      </div>

      <div v-if="!schedule" class="flex flex-col gap-2">
        <span
          class="text-xs font-medium tracking-wide uppercase text-n-slate-11"
        >
          {{ t('OUTSIDER_AGENDA.LOG.HOW') }}
        </span>
        <div class="flex flex-wrap gap-2" role="radiogroup">
          <button
            v-for="key in RESULTS"
            :key="key"
            type="button"
            role="radio"
            :aria-checked="result === key"
            class="px-3 py-1.5 text-sm rounded-full outline outline-1 -outline-offset-1"
            :class="chip(result === key)"
            @click="result = key"
          >
            {{ t(`OUTSIDER_AGENDA.RESULTS.${key.toUpperCase()}`) }}
          </button>
        </div>
      </div>

      <label class="flex flex-col gap-2 mb-0">
        <span
          class="text-xs font-medium tracking-wide uppercase text-n-slate-11"
        >
          {{
            schedule
              ? t('OUTSIDER_AGENDA.LOG.SUBJECT')
              : t('OUTSIDER_AGENDA.LOG.NOTE')
          }}
        </span>
        <textarea
          v-model="note"
          :rows="schedule ? 2 : 3"
          maxlength="2000"
          class="w-full !h-auto px-3 py-2 mb-0 text-sm rounded-lg resize-none bg-n-solid-1 outline outline-1 -outline-offset-1 outline-n-weak"
          :placeholder="
            schedule
              ? t('OUTSIDER_AGENDA.LOG.SUBJECT_PLACEHOLDER')
              : t('OUTSIDER_AGENDA.LOG.NOTE_PLACEHOLDER')
          "
        />
      </label>

      <label
        v-if="schedule && !request.opportunity && deals.length"
        class="flex flex-col gap-2 mb-0"
      >
        <span
          class="text-xs font-medium tracking-wide uppercase text-n-slate-11"
        >
          {{ t('OUTSIDER_AGENDA.LOG.DEAL') }}
        </span>
        <select
          v-model="dealId"
          class="w-full pl-3 pr-8 py-2 mb-0 text-sm rounded-lg bg-n-solid-1 outline outline-1 -outline-offset-1 outline-n-weak"
        >
          <option value="">{{ t('OUTSIDER_AGENDA.LOG.NO_DEAL') }}</option>
          <option v-for="deal in deals" :key="deal.id" :value="deal.id">
            {{ deal.code }} · {{ deal.title }}
          </option>
        </select>
      </label>

      <div class="flex flex-col gap-2">
        <span
          class="text-xs font-medium tracking-wide uppercase text-n-slate-11"
        >
          {{ t('OUTSIDER_AGENDA.LOG.NEXT') }}
        </span>
        <div class="flex flex-wrap gap-2">
          <button
            v-for="choice in choices"
            :key="choice.key"
            type="button"
            class="px-3 py-1.5 text-sm rounded-full outline outline-1 -outline-offset-1"
            :class="chip(nextChoice === choice.key)"
            @click="pickChoice(choice)"
          >
            {{ choice.label }}
          </button>
        </div>
        <div v-if="hasNext" class="grid gap-2 sm:grid-cols-[1fr_8rem_1fr]">
          <input
            v-model="nextDate"
            type="date"
            required
            class="w-full px-3 py-2 mb-0 text-sm rounded-lg bg-n-solid-1 outline outline-1 -outline-offset-1 outline-n-weak"
            :aria-label="t('OUTSIDER_AGENDA.LOG.DATE')"
            @change="nextChoice = 'custom'"
          />
          <input
            v-model="nextTime"
            type="time"
            required
            class="w-full px-3 py-2 mb-0 text-sm rounded-lg bg-n-solid-1 outline outline-1 -outline-offset-1 outline-n-weak"
            :aria-label="t('OUTSIDER_AGENDA.LOG.TIME')"
          />
          <select
            v-model="assigneeId"
            :disabled="!manager"
            class="w-full pl-3 pr-8 py-2 mb-0 text-sm rounded-lg bg-n-solid-1 outline outline-1 -outline-offset-1 outline-n-weak disabled:opacity-80"
            :aria-label="t('OUTSIDER_AGENDA.LOG.ASSIGNEE')"
          >
            <option
              v-for="person in assigneeOptions"
              :key="person.id"
              :value="person.id"
            >
              {{ person.name }}
            </option>
          </select>
        </div>
      </div>

      <label
        v-if="canWriteErp"
        class="flex items-start gap-3 px-4 py-3 mb-0 cursor-pointer rounded-xl bg-n-teal-2 outline outline-1 -outline-offset-1 outline-n-teal-6"
      >
        <input
          v-model="concludeErp"
          type="checkbox"
          class="mt-0.5 size-4 shrink-0 accent-[var(--color-teal-9,#0f6b3e)]"
        />
        <span class="flex flex-col gap-0.5">
          <span class="text-sm text-n-slate-12">
            {{
              hasNext
                ? t('OUTSIDER_AGENDA.LOG.CONCLUDE_ERP_NEXT', {
                    date: shortDate(nextDate),
                  })
                : t('OUTSIDER_AGENDA.LOG.CONCLUDE_ERP')
            }}
          </span>
          <span class="text-xs text-n-slate-11">
            {{ t('OUTSIDER_AGENDA.LOG.CONCLUDE_ERP_HINT') }}
          </span>
        </span>
      </label>
    </div>

    <template #footer>
      <div class="flex flex-wrap items-center justify-between w-full gap-3">
        <span class="flex-1 min-w-[12rem] text-xs text-n-slate-11">
          {{ destination }}
        </span>
        <div class="flex items-center gap-2">
          <Button
            type="button"
            faded
            slate
            :label="t('OUTSIDER_AGENDA.LOG.LATER')"
            @click="dialogRef?.close()"
          />
          <Button
            type="submit"
            teal
            icon="i-lucide-circle-check"
            :label="confirmLabel"
            :is-loading="saving"
            :disabled="!canSave"
          />
        </div>
      </div>
    </template>
  </Dialog>
</template>
