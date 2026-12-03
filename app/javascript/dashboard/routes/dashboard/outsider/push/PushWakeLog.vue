<script setup>
// OUTSIDER (push no celular): para administradores, em Minhas notificações: os últimos avisos de ligação
// (Outsider::Voice::WakeLog) e onde cada um parou: saiu do servidor para quantos aparelhos (com o erro do serviço de
// push), chegou no celular, o que a pessoa tocou e como a ligação acabou. Responde "por que o celular dela não tocou?".
// As horas têm segundos e o selo fica âmbar onde o aviso demorou: no servidor (saiu tarde) ou no celular (chegou tarde).
import { onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import OutsiderPushAPI from 'dashboard/api/outsider/push';
import Icon from 'dashboard/components-next/icon/Icon.vue';

const { t } = useI18n();
const entries = ref([]);
const isLoading = ref(false);
const loadFailed = ref(false);

const load = async () => {
  isLoading.value = true;
  try {
    const { data } = await OutsiderPushAPI.wakeLog();
    entries.value = data;
    loadFailed.value = false;
  } catch {
    loadFailed.value = true;
  } finally {
    isLoading.value = false;
  }
};

const dateOf = seconds =>
  new Date(seconds * 1000).toLocaleString('pt-BR', {
    day: '2-digit',
    month: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    second: '2-digit',
  });

const clockOf = seconds =>
  new Date(seconds * 1000).toLocaleTimeString('pt-BR', {
    hour: '2-digit',
    minute: '2-digit',
    second: '2-digit',
  });

const origin = entry => {
  if (entry.test) return t('OUTSIDER_PUSH.WAKE_LOG.FROM_TEST');
  return entry.customer
    ? t('OUTSIDER_PUSH.WAKE_LOG.FROM_CUSTOMER', { number: entry.caller })
    : t('OUTSIDER_PUSH.WAKE_LOG.FROM_EXTENSION', { number: entry.caller });
};

// demorou: o aviso saiu do servidor mais de SLOW_SEND s depois do pedido da central, ou chegou no celular mais de
// SLOW_ARRIVE s depois de sair
const SLOW_SEND = 5;
const SLOW_ARRIVE = 10;

// cada etapa vira um selo: { text, tone }; ok = verde, wait = âmbar, bad = vermelho
const TONES = {
  ok: 'bg-n-teal-3 text-n-teal-11',
  wait: 'bg-n-amber-3 text-n-amber-11',
  bad: 'bg-n-ruby-3 text-n-ruby-11',
  info: 'bg-n-alpha-2 text-n-slate-11',
};

const stepsOf = entry => {
  const devices = entry.devices || [];
  const ok = devices.filter(device => device.ok).length;
  const steps = [];
  if (!entry.sent_at) {
    steps.push({ text: t('OUTSIDER_PUSH.WAKE_LOG.NOT_SENT'), tone: 'wait' });
  } else if (ok) {
    steps.push({
      text: t('OUTSIDER_PUSH.WAKE_LOG.SENT', {
        time: clockOf(entry.sent_at),
        ok,
        total: devices.length,
      }),
      // o teste sai de propósito alguns segundos depois do pedido
      tone: !entry.test && entry.sent_at - entry.at > SLOW_SEND ? 'wait' : 'ok',
    });
  } else {
    steps.push({
      text: t('OUTSIDER_PUSH.WAKE_LOG.SEND_FAILED', {
        error: devices.map(device => device.error).join(', ') || '-',
      }),
      tone: 'bad',
    });
  }
  if (entry.received_at) {
    const after = Math.max(0, entry.received_at - (entry.sent_at || entry.at));
    steps.push({
      text: t('OUTSIDER_PUSH.WAKE_LOG.ARRIVED', {
        time: clockOf(entry.received_at),
        n: after,
      }),
      tone: after > SLOW_ARRIVE ? 'wait' : 'ok',
    });
  } else if (ok) {
    steps.push({ text: t('OUTSIDER_PUSH.WAKE_LOG.NOT_ARRIVED'), tone: 'wait' });
  }
  if (entry.action) {
    steps.push({
      text: t(`OUTSIDER_PUSH.WAKE_LOG.ACTIONS.${entry.action.toUpperCase()}`),
      tone: 'info',
    });
  }
  if (entry.outcome) {
    steps.push({
      text: t(`OUTSIDER_PUSH.WAKE_LOG.OUTCOMES.${entry.outcome.toUpperCase()}`),
      tone: entry.outcome === 'missed' ? 'wait' : 'info',
    });
  }
  return steps;
};

onMounted(load);
</script>

<template>
  <section
    class="p-4 outline outline-1 -outline-offset-1 outline-n-container rounded-2xl bg-n-solid-2"
    data-testid="push-wake-log"
  >
    <div class="flex items-center gap-2">
      <Icon icon="i-lucide-phone-incoming" class="size-4 text-n-slate-12" />
      <h3 class="flex-1 mb-0 text-[15px] font-semibold text-n-slate-12">
        {{ t('OUTSIDER_PUSH.WAKE_LOG.TITLE') }}
      </h3>
      <button
        type="button"
        class="grid rounded-lg size-8 place-items-center text-n-slate-11 hover:bg-n-alpha-2 disabled:opacity-50"
        :title="t('OUTSIDER_PUSH.WAKE_LOG.REFRESH')"
        :disabled="isLoading"
        @click="load"
      >
        <Icon
          icon="i-lucide-refresh-cw"
          class="size-4"
          :class="{ 'animate-spin': isLoading }"
        />
      </button>
    </div>
    <p class="mt-1 mb-2 text-sm text-n-slate-11">
      {{ t('OUTSIDER_PUSH.WAKE_LOG.HELP') }}
    </p>
    <p v-if="loadFailed" class="mb-0 text-sm text-n-ruby-11">
      {{ t('OUTSIDER_PUSH.ERROR') }}
    </p>
    <p v-else-if="!entries.length" class="mb-0 text-sm text-n-slate-11">
      {{ t('OUTSIDER_PUSH.WAKE_LOG.EMPTY') }}
    </p>
    <div
      v-for="entry in entries"
      :key="`${entry.linkedid}|${entry.target}`"
      class="py-2.5 border-t border-n-weak first:border-t-0"
    >
      <div class="flex items-baseline gap-2 text-sm">
        <span class="font-semibold truncate text-n-slate-12">
          {{ entry.name || '-' }}
        </span>
        <span class="text-xs truncate text-n-slate-11">
          {{ origin(entry) }}
        </span>
        <span class="ml-auto text-xs whitespace-nowrap text-n-slate-11">
          {{ dateOf(entry.at) }}
        </span>
      </div>
      <div class="flex flex-wrap gap-1.5 mt-1.5">
        <span
          v-for="(step, index) in stepsOf(entry)"
          :key="index"
          class="px-2 py-0.5 text-xs font-medium rounded-full break-all"
          :class="TONES[step.tone]"
        >
          {{ step.text }}
        </span>
      </div>
    </div>
  </section>
</template>
