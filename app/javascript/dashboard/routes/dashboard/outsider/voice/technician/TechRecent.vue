<script setup>
// OUTSIDER (técnicos): aba Recentes do Meu telefone, por dia.
// OUTSIDER (app Somos Chat): histórico de ligações (só o histórico, nunca a gravação), pelo voice/history do servidor:
// - consultor: só as dele (as que fez ou tentou, as que atendeu e as que tocaram para ele sem resposta);
// - administrador: as de todos, com "Consultor: Todos" no topo para ver um só, e o nome de quem atendeu ou ligou.
// Filtros Todas, Não atendidas, Feitas e Recebidas (com o número dos últimos 7 dias). Tentativas seguidas do mesmo número
// viram uma linha só, com a quantidade. Um toque liga de novo; a estrela guarda nos Favoritos.
import { computed, onMounted, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import VoiceAPI from 'dashboard/api/outsider/voice';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import { dial } from '../phone';
import { formatPhone, formatTalkTime } from '../format';
import { colleagueOf } from './techStore';
import TechStar from './TechStar.vue';

const KINDS = ['all', 'missed', 'out', 'in'];
const NOT_ANSWERED = ['missed', 'unanswered', 'busy', 'failed'];

const { t, locale } = useI18n();
const kind = ref('all');
const agent = ref('');
const calls = ref([]);
const agents = ref([]);
const admin = ref(false);
const missed = ref(0);
const page = ref(1);
const more = ref(false);
const loading = ref(false);
const loaded = ref(false);

const load = async (reset = true) => {
  if (reset) page.value = 1;
  loading.value = true;
  try {
    const { data } = await VoiceAPI.history({
      kind: kind.value,
      user_id: agent.value || undefined,
      page: page.value,
    });
    calls.value = reset ? data.calls : [...calls.value, ...data.calls];
    more.value = data.more;
    admin.value = data.admin;
    agents.value = data.agents || [];
    missed.value = data.missed || 0;
  } catch {
    if (reset) calls.value = [];
  } finally {
    loading.value = false;
    loaded.value = true;
  }
};

watch([kind, agent], () => load(true));
onMounted(() => load(true));

const dayKey = date =>
  `${date.getFullYear()}-${date.getMonth()}-${date.getDate()}`;

const dayLabel = date => {
  const today = new Date();
  const yesterday = new Date();
  yesterday.setDate(today.getDate() - 1);
  if (dayKey(date) === dayKey(today)) return t('OUTSIDER_VOICE.TECH.TODAY');
  if (dayKey(date) === dayKey(yesterday))
    return t('OUTSIDER_VOICE.TECH.YESTERDAY');
  return date.toLocaleDateString(locale.value.replace('_', '-'), {
    weekday: 'long',
    day: 'numeric',
    month: 'long',
  });
};

const notAnswered = call => NOT_ANSWERED.includes(call.status);

// a mesma pessoa, no mesmo sentido, sem resposta, uma atrás da outra: "Patrícia (2)"
const repeats = (call, before) =>
  !!before &&
  notAnswered(call) &&
  notAnswered(before) &&
  call.number === before.number &&
  call.direction === before.direction &&
  call.agent === before.agent;

const groups = computed(() => {
  const result = [];
  calls.value.forEach(call => {
    const date = new Date(call.started_at);
    const key = dayKey(date);
    let group = result[result.length - 1];
    if (!group || group.key !== key) {
      group = { key, label: dayLabel(date), calls: [] };
      result.push(group);
    }
    const before = group.calls[group.calls.length - 1];
    if (repeats(call, before)) before.times += 1;
    else group.calls.push({ ...call, times: 1 });
  });
  return result;
});

const nameOf = call => {
  if (call.name) return call.name;
  if (call.internal) {
    return (
      colleagueOf(call.number)?.name ||
      t('OUTSIDER_VOICE.CALL.INTERNAL', { extension: call.number })
    );
  }
  return formatPhone(call.number);
};

const time = call =>
  new Date(call.started_at).toLocaleTimeString(locale.value.replace('_', '-'), {
    hour: '2-digit',
    minute: '2-digit',
  });

// "↙ Recebida · atendida por você · 4 min", "↗ Feita · não atendeu", "↙ Não atendida"
const detail = call => {
  const parts = [];
  if (call.direction === 'in') {
    parts.push(
      notAnswered(call)
        ? t('OUTSIDER_VOICE.TECH.HISTORY.IN_MISSED')
        : t('OUTSIDER_VOICE.TECH.HISTORY.IN')
    );
    if (!notAnswered(call) && !admin.value && call.mine)
      parts.push(t('OUTSIDER_VOICE.TECH.HISTORY.BY_YOU'));
  } else {
    parts.push(t('OUTSIDER_VOICE.TECH.HISTORY.OUT'));
    if (call.status === 'busy')
      parts.push(t('OUTSIDER_VOICE.TECH.HISTORY.BUSY'));
    else if (notAnswered(call))
      parts.push(t('OUTSIDER_VOICE.TECH.HISTORY.NO_ANSWER'));
  }
  if (call.talk_seconds > 0) parts.push(formatTalkTime(call.talk_seconds));
  if (call.internal && !call.name?.includes('→'))
    parts.push(
      t('OUTSIDER_VOICE.TECH.HISTORY.EXTENSION', { extension: call.number })
    );
  return parts.join(' · ');
};

const callBack = call => {
  const error = dial(call.number);
  if (error) useAlert(t(`OUTSIDER_VOICE.PHONE.ERRORS.${error}`));
};
</script>

<template>
  <div class="pb-4">
    <label
      v-if="admin"
      class="flex items-center gap-2 px-3 mx-3 mt-3 border rounded-xl h-11 border-[#cfe6d8] bg-[#f3f8f4] text-[#00663B] dark:bg-n-alpha-2 dark:border-n-weak dark:text-n-slate-12"
    >
      <span class="text-sm font-semibold shrink-0">
        {{ t('OUTSIDER_VOICE.TECH.HISTORY.AGENT') }}
      </span>
      <select
        v-model="agent"
        class="flex-1 min-w-0 !mb-0 !h-auto !p-0 !border-0 !bg-transparent !outline-none !shadow-none text-sm font-semibold !text-inherit"
        data-testid="outsider-tech-history-agent"
      >
        <option value="">{{ t('OUTSIDER_VOICE.TECH.ALL') }}</option>
        <option v-for="item in agents" :key="item.id" :value="String(item.id)">
          {{ item.name }}
        </option>
      </select>
    </label>

    <div class="flex gap-2 px-3.5 pt-3.5 pb-1 overflow-x-auto no-scrollbar">
      <button
        v-for="item in KINDS"
        :key="item"
        type="button"
        class="px-3.5 h-9 text-[13.5px] font-semibold rounded-full whitespace-nowrap shrink-0"
        :class="[
          kind === item
            ? 'bg-[#d9f5c4] text-[#00663B]'
            : 'bg-n-alpha-2 text-n-slate-11',
          item === 'missed' && kind !== item ? '!text-[#c62828]' : '',
        ]"
        :data-testid="`outsider-tech-history-${item}`"
        @click="kind = item"
      >
        {{ t(`OUTSIDER_VOICE.TECH.HISTORY.KIND.${item.toUpperCase()}`) }}
        <span v-if="item === 'missed' && missed">{{ missed }}</span>
      </button>
    </div>

    <p
      v-if="loaded && !calls.length"
      class="px-6 py-10 text-sm text-center text-n-slate-11"
    >
      {{ t('OUTSIDER_VOICE.TECH.RECENT_EMPTY') }}
    </p>

    <template v-for="group in groups" :key="group.key">
      <p
        class="px-4 pt-3 pb-1 mb-0 text-[13px] font-bold tracking-wide uppercase text-[#00663B] dark:text-n-slate-11"
      >
        {{ group.label }}
      </p>
      <div
        v-for="call in group.calls"
        :key="call.id"
        class="flex items-center gap-3 ps-4 pe-3"
        :data-testid="`outsider-tech-call-${call.id}`"
      >
        <Avatar
          :name="nameOf(call)"
          :src="call.thumbnail || ''"
          :size="48"
          rounded-full
          class="shrink-0"
        />
        <div
          class="flex items-center flex-1 min-w-0 gap-1 py-3 border-b border-n-weak"
        >
          <button
            type="button"
            class="flex-1 min-w-0 text-left"
            :aria-label="
              t('OUTSIDER_VOICE.TECH.CALL_TO', { name: nameOf(call) })
            "
            @click="callBack(call)"
          >
            <span
              class="block text-[15.5px] font-semibold truncate"
              :class="
                call.direction === 'in' && notAnswered(call)
                  ? 'text-[#d32f2f]'
                  : 'text-n-slate-12'
              "
            >
              {{ nameOf(call) }}
              <template v-if="call.times > 1">({{ call.times }})</template>
            </span>
            <span
              class="flex items-center gap-1 mt-0.5 text-[13.5px]"
              :class="notAnswered(call) ? 'text-[#c62828]' : 'text-n-slate-11'"
            >
              <span
                :class="
                  call.direction === 'in'
                    ? 'i-lucide-arrow-down-left'
                    : 'i-lucide-arrow-up-right'
                "
                class="size-3.5 shrink-0"
              />
              <span class="truncate">{{ detail(call) }}</span>
            </span>
            <span
              v-if="admin && !call.internal"
              class="inline-block max-w-full px-2 py-0.5 mt-1 text-[11px] font-bold truncate rounded-full"
              :class="
                call.agent
                  ? 'bg-[#e3f8d2] text-[#00663B]'
                  : 'bg-n-alpha-2 text-n-slate-11'
              "
            >
              {{ call.agent || t('OUTSIDER_VOICE.TECH.HISTORY.NOBODY') }}
            </span>
          </button>
          <span class="text-[12.5px] text-n-slate-11 shrink-0">
            {{ time(call) }}
          </span>
          <TechStar
            :number="String(call.number || '')"
            :name="call.name?.includes('→') ? '' : call.name || ''"
            :thumbnail="call.thumbnail || ''"
            size="size-[18px]"
            class="!size-9"
          />
          <button
            type="button"
            class="grid rounded-full size-11 place-content-center shrink-0 bg-[#e1f5e3] text-[#00663B] active:brightness-95"
            :aria-label="t('OUTSIDER_VOICE.TECH.CALL_BACK')"
            @click="callBack(call)"
          >
            <span class="i-lucide-phone size-5" />
          </button>
        </div>
      </div>
    </template>

    <button
      v-if="more && !loading"
      type="button"
      class="block mx-auto my-3 text-sm font-semibold text-[#00663B]"
      @click="
        page += 1;
        load(false);
      "
    >
      {{ t('OUTSIDER_VOICE.TECH.LOAD_MORE') }}
    </button>
    <p v-if="loading" class="py-4 text-sm text-center text-n-slate-11">
      {{ t('OUTSIDER_VOICE.TECH.LOADING') }}
    </p>
  </div>
</template>
