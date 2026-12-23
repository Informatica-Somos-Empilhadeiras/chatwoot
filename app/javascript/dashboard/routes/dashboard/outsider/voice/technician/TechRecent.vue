<script setup>
// OUTSIDER (técnicos): aba Recentes do Meu telefone, por dia.
// OUTSIDER (app Somos Chat): histórico de ligações (só o histórico, nunca a gravação), pelo voice/history do servidor:
// - consultor: só as dele (as que fez ou tentou, as que atendeu e as que tocaram para ele sem resposta);
// - administrador: as de todos, com "Consultor: Todos" no topo para ver um só, e o nome de quem atendeu ou ligou.
// Filtros Todas, Feitas, Recebidas e Não atendidas (com o número dos últimos 7 dias). Um toque liga de novo; a estrela
// guarda nos Favoritos.
import { computed, onMounted, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import VoiceAPI from 'dashboard/api/outsider/voice';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import { dial } from '../phone';
import { formatPhone, formatTalkTime } from '../format';
import { colleagueOf } from './techStore';
import { isFavorite, toggleFavorite } from './favorites';

const KINDS = ['all', 'out', 'in', 'missed'];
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
    group.calls.push(call);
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

const notAnswered = call => NOT_ANSWERED.includes(call.status);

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

const star = call =>
  toggleFavorite({
    number: call.number,
    name: call.name?.includes('→') ? '' : call.name,
    thumbnail: call.thumbnail,
  });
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

    <div class="flex gap-1.5 px-3 pt-3 pb-1 overflow-x-auto no-scrollbar">
      <button
        v-for="item in KINDS"
        :key="item"
        type="button"
        class="px-2.5 h-8 text-[13px] font-semibold rounded-full whitespace-nowrap shrink-0"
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
        class="px-4 pt-3 pb-1 mb-0 text-xs font-bold tracking-wide uppercase text-[#00663B] dark:text-n-slate-11"
      >
        {{ group.label }}
      </p>
      <div
        v-for="call in group.calls"
        :key="call.id"
        class="flex items-center gap-3 ps-4 pe-2"
      >
        <Avatar
          :name="nameOf(call)"
          :src="call.thumbnail || ''"
          :size="44"
          rounded-full
          class="shrink-0"
        />
        <button
          type="button"
          class="flex-1 min-w-0 py-2.5 text-left border-b border-n-weak"
          :aria-label="t('OUTSIDER_VOICE.TECH.CALL_TO', { name: nameOf(call) })"
          @click="callBack(call)"
        >
          <span class="flex items-baseline justify-between gap-2">
            <span
              class="text-[15px] font-semibold truncate"
              :class="
                call.direction === 'in' && notAnswered(call)
                  ? 'text-[#e53935]'
                  : 'text-n-slate-12'
              "
            >
              {{ nameOf(call) }}
            </span>
            <span class="text-xs text-n-slate-11 shrink-0">{{
              time(call)
            }}</span>
          </span>
          <span class="flex items-center justify-between gap-2 mt-0.5">
            <span
              class="flex items-center gap-1 text-[13px] truncate"
              :class="
                call.direction === 'out' && notAnswered(call)
                  ? 'text-[#c62828]'
                  : 'text-n-slate-11'
              "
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
              class="px-2 py-0.5 text-[11px] font-bold rounded-full shrink-0"
              :class="
                call.agent
                  ? 'bg-[#e3f8d2] text-[#00663B]'
                  : 'bg-n-alpha-2 text-n-slate-11'
              "
            >
              {{ call.agent || t('OUTSIDER_VOICE.TECH.HISTORY.NOBODY') }}
            </span>
          </span>
        </button>
        <button
          type="button"
          class="grid rounded-full size-9 place-content-center text-n-slate-10 shrink-0"
          :aria-label="t('OUTSIDER_VOICE.TECH.FAVORITE')"
          @click="star(call)"
        >
          <span
            :class="
              isFavorite(call.number)
                ? 'i-ph-star-fill text-[#f5b800]'
                : 'i-lucide-star'
            "
            class="size-[18px]"
          />
        </button>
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
