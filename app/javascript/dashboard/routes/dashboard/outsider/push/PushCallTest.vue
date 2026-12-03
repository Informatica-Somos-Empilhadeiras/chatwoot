<script setup>
// OUTSIDER (push no celular): "Testar ligação com o app fechado". O Chatwoot manda, daqui a alguns segundos, um aviso
// de ligação de mentira para os aparelhos da pessoa (Outsider::Voice::Wake#start_test): ela fecha o app, o aviso toca,
// ela toca em Atender ou Recusar e, de volta aqui, vê onde ele chegou: saiu do servidor (e o que o serviço de push
// respondeu para cada aparelho), chegou no aparelho e o que ela tocou. O teste em andamento fica guardado no aparelho
// (o app pode ter sido fechado) e tocar no aviso abre esta tela com ?outsider_push_test=id. No celular, "Fazer aparecer
// na tela" abre os passos do pop-up (o Android mostra os avisos de app instalado pelo Chrome só na lista sem ele).
// Aviso que chegou atrasado mostra quantos segundos levou e como resolver.
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useEventListener } from '@vueuse/core';
import { useAlert } from 'dashboard/composables';
import OutsiderPushAPI from 'dashboard/api/outsider/push';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { isAppleMobile, openPushHelp } from './pushDevice';

const STORE = 'outsider_push_call_test';
// depois disto o teste guardado não vale mais
const KEEP = 10 * 60 * 1000;
// pergunta ao servidor a cada 2 s (o relógio da contagem anda a cada 1 s)
const POLL_EVERY = 2;
// saiu do servidor e o aparelho não disse que chegou neste tempo: não chegou
const ARRIVE_WAIT = 45000;
// chegou mais de tantos segundos depois de sair: o celular segurou o aviso (economia de bateria, Não perturbe)
const SLOW_SECONDS = 10;
// no celular o aviso pode chegar só na lista de notificações (sem o pop-up ligado): mostra como fazer aparecer na tela
const isPhone = /Android/.test(navigator.userAgent) || isAppleMobile();

const { t } = useI18n();
const route = useRoute();
const router = useRouter();
const test = ref(null);
const status = ref(null);
const now = ref(Date.now());
const isStarting = ref(false);
let timer = null;
let ticks = 0;

const remember = value => {
  try {
    if (value) localStorage.setItem(STORE, JSON.stringify(value));
    else localStorage.removeItem(STORE);
  } catch {
    // sem localStorage o resultado só aparece enquanto esta tela estiver aberta
  }
};

const stored = () => {
  try {
    const value = JSON.parse(localStorage.getItem(STORE) || 'null');
    return value && Date.now() - value.startedAt < KEEP ? value : null;
  } catch {
    return null;
  }
};

const devices = computed(() => status.value?.devices || []);
const sentAt = computed(() =>
  status.value?.sent_at ? status.value.sent_at * 1000 : null
);
const delivered = computed(() => devices.value.some(device => device.ok));
// quanto o aviso levou do servidor até o aparelho (as duas horas são do servidor)
const arrivalSeconds = computed(() =>
  status.value?.received_at && status.value?.sent_at
    ? Math.max(0, status.value.received_at - status.value.sent_at)
    : null
);
const slow = computed(() => arrivalSeconds.value > SLOW_SECONDS);
const lost = computed(
  () =>
    delivered.value &&
    !status.value?.received_at &&
    !status.value?.action &&
    now.value - sentAt.value > ARRIVE_WAIT
);

// waiting: o aviso ainda não saiu; sending: saiu, esperando o aparelho; arrived: chegou, esperando o toque; ok: a
// pessoa tocou em Atender ou Recusar; refused: o serviço de push não aceitou nenhum aparelho; lost: saiu e não chegou
const phase = computed(() => {
  if (!test.value) return null;
  if (status.value?.action) return 'ok';
  if (status.value?.received_at) return 'arrived';
  if (sentAt.value && !delivered.value) return 'refused';
  if (lost.value) return 'lost';
  return sentAt.value ? 'sending' : 'waiting';
});
const finished = computed(() =>
  ['ok', 'refused', 'lost'].includes(phase.value)
);
// recusado ainda pode chegar (o serviço de push aceitou e demorou a responder): segue conferindo até ARRIVE_WAIT
const settled = computed(
  () =>
    finished.value &&
    !(phase.value === 'refused' && now.value - sentAt.value < ARRIVE_WAIT)
);

const secondsLeft = computed(() => {
  if (!test.value) return 0;
  const at = test.value.startedAt + test.value.delay * 1000;
  return Math.max(0, Math.ceil((at - now.value) / 1000));
});

const timeOf = seconds =>
  seconds
    ? new Date(seconds * 1000).toLocaleTimeString('pt-BR', {
        hour: '2-digit',
        minute: '2-digit',
        second: '2-digit',
      })
    : '';

const stop = () => {
  clearInterval(timer);
  timer = null;
};

const poll = async () => {
  now.value = Date.now();
  if (!test.value) return;
  if (Date.now() - test.value.startedAt > KEEP) {
    stop();
    return;
  }
  try {
    const { data } = await OutsiderPushAPI.callTestStatus(test.value.id);
    status.value = data;
  } catch (error) {
    if (error?.response?.status === 404) {
      test.value = null;
      remember(null);
    }
  }
  if (settled.value) stop();
};

const watchTest = () => {
  stop();
  poll();
  timer = setInterval(() => {
    now.value = Date.now();
    ticks += 1;
    if (!document.hidden && ticks % POLL_EVERY === 0) poll();
  }, 1000);
};

const start = async () => {
  isStarting.value = true;
  try {
    const { data } = await OutsiderPushAPI.callTest(route.path);
    test.value = { id: data.id, delay: data.delay, startedAt: Date.now() };
    status.value = null;
    remember(test.value);
    watchTest();
  } catch (error) {
    useAlert(
      error?.response?.data?.error === 'no_devices'
        ? t('OUTSIDER_PUSH.CALL_TEST.NO_DEVICES')
        : t('OUTSIDER_PUSH.ERROR')
    );
  } finally {
    isStarting.value = false;
  }
};

const reset = () => {
  stop();
  test.value = null;
  status.value = null;
  remember(null);
};

// voltou para o app (ou o aviso abriu esta tela): confere na hora
useEventListener(document, 'visibilitychange', () => {
  if (!document.hidden && test.value && !settled.value) poll();
});

// tocar no aviso do teste abre esta tela com ?outsider_push_test=id (com a tela já aberta, só o endereço muda)
const resume = fromPush => {
  const saved = stored();
  if (fromPush) {
    const query = { ...route.query };
    delete query.outsider_push_test;
    router.replace({ query }).catch(() => {});
  }
  if (fromPush && saved?.id !== fromPush) {
    test.value = { id: String(fromPush), delay: 0, startedAt: Date.now() };
  } else if (saved) {
    test.value = saved;
  }
  if (test.value) watchTest();
};

onMounted(() => resume(route.query.outsider_push_test));

watch(
  () => route.query.outsider_push_test,
  fromPush => {
    if (fromPush) resume(fromPush);
  }
);

onBeforeUnmount(stop);
</script>

<template>
  <div
    class="p-3 mt-3 border rounded-xl border-n-weak bg-n-surface-1"
    data-testid="push-call-test"
  >
    <div class="flex items-start gap-3">
      <span
        class="grid rounded-lg size-9 place-items-center shrink-0 bg-n-teal-3 text-n-teal-11"
      >
        <Icon icon="i-lucide-phone-incoming" class="size-[18px]" />
      </span>
      <span class="flex-1 min-w-0">
        <b class="block text-sm text-n-slate-12">
          {{ t('OUTSIDER_PUSH.CALL_TEST.TITLE') }}
        </b>
        <span class="block text-xs text-n-slate-11">
          {{ t('OUTSIDER_PUSH.CALL_TEST.HELP') }}
        </span>
      </span>
    </div>

    <button
      v-if="!test"
      type="button"
      class="flex items-center gap-1.5 px-3.5 py-1.5 mt-3 text-sm font-semibold text-white rounded-lg bg-n-teal-9 disabled:opacity-60"
      :disabled="isStarting"
      data-testid="push-call-test-start"
      @click="start"
    >
      <Icon icon="i-lucide-bell-ring" class="size-4" />
      {{ t('OUTSIDER_PUSH.CALL_TEST.START') }}
    </button>

    <div v-else class="mt-3 text-sm">
      <p
        v-if="phase === 'waiting'"
        class="p-2.5 mb-2 font-semibold rounded-lg bg-n-amber-3 text-n-amber-11"
      >
        {{ t('OUTSIDER_PUSH.CALL_TEST.CLOSE_NOW', { n: secondsLeft }) }}
      </p>
      <ul class="flex flex-col gap-1.5 mb-0">
        <li
          v-for="(device, index) in devices"
          :key="index"
          class="flex items-start gap-2"
          :class="device.ok ? 'text-n-slate-12' : 'text-n-ruby-11'"
        >
          <Icon
            :icon="device.ok ? 'i-lucide-check' : 'i-lucide-x'"
            class="size-4 mt-0.5 shrink-0"
          />
          <span class="min-w-0 break-words">
            {{
              device.ok
                ? t('OUTSIDER_PUSH.CALL_TEST.SENT', {
                    label: device.label,
                    time: timeOf(status.sent_at),
                  })
                : t('OUTSIDER_PUSH.CALL_TEST.SEND_FAILED', {
                    label: device.label,
                    error: device.error,
                  })
            }}
          </span>
        </li>
        <li
          v-if="status?.received_at"
          class="flex items-start gap-2"
          :class="slow ? 'text-n-amber-11' : 'text-n-slate-12'"
        >
          <Icon
            :icon="slow ? 'i-lucide-triangle-alert' : 'i-lucide-check'"
            class="size-4 mt-0.5 shrink-0"
          />
          {{
            t('OUTSIDER_PUSH.CALL_TEST.ARRIVED', {
              time: timeOf(status.received_at),
              n: arrivalSeconds,
            })
          }}
        </li>
        <li
          v-if="status?.action"
          class="flex items-start gap-2 text-n-slate-12"
        >
          <Icon icon="i-lucide-check" class="size-4 mt-0.5 shrink-0" />
          {{
            t('OUTSIDER_PUSH.CALL_TEST.TAPPED', {
              action: t(
                `OUTSIDER_PUSH.CALL_TEST.ACTIONS.${status.action.toUpperCase()}`
              ),
              time: timeOf(status.action_at),
            })
          }}
        </li>
        <li
          v-if="phase === 'sending' || phase === 'arrived'"
          class="flex items-center gap-2 text-n-slate-11"
        >
          <Icon icon="i-lucide-loader-circle" class="size-4 animate-spin" />
          {{
            phase === 'sending'
              ? t('OUTSIDER_PUSH.CALL_TEST.WAITING_DEVICE')
              : t('OUTSIDER_PUSH.CALL_TEST.WAITING_TAP')
          }}
        </li>
      </ul>
      <p
        v-if="phase === 'ok'"
        class="p-2.5 mt-2 mb-0 font-semibold rounded-lg bg-n-teal-3 text-n-teal-11"
      >
        {{ t('OUTSIDER_PUSH.CALL_TEST.OK') }}
      </p>
      <p
        v-else-if="phase === 'refused' || phase === 'lost'"
        class="p-2.5 mt-2 mb-0 rounded-lg bg-n-ruby-3 text-n-ruby-11"
      >
        {{
          phase === 'refused'
            ? t('OUTSIDER_PUSH.CALL_TEST.REFUSED')
            : t('OUTSIDER_PUSH.CALL_TEST.LOST')
        }}
      </p>
      <p
        v-if="slow"
        class="p-2.5 mt-2 mb-0 rounded-lg bg-n-amber-3 text-n-amber-11"
        data-testid="push-call-test-slow"
      >
        {{ t('OUTSIDER_PUSH.CALL_TEST.SLOW', { n: arrivalSeconds }) }}
        <button
          type="button"
          class="font-semibold underline"
          @click="openPushHelp({ step: 'slow', detail: '' })"
        >
          {{ t('OUTSIDER_PUSH.CALL_TEST.HOW_FIX') }}
        </button>
      </p>
      <p
        v-if="isPhone && (phase === 'ok' || phase === 'arrived')"
        class="mt-2 mb-0 text-xs text-n-slate-11"
      >
        {{ t('OUTSIDER_PUSH.CALL_TEST.POPUP_HINT') }}
        <button
          type="button"
          class="font-semibold text-n-blue-11 hover:underline"
          data-testid="push-call-test-popup"
          @click="openPushHelp({ step: 'popup', detail: '' })"
        >
          {{ t('OUTSIDER_PUSH.CALL_TEST.POPUP_FIX') }}
        </button>
      </p>
      <div class="flex flex-wrap items-center gap-2 mt-3">
        <button
          v-if="phase === 'refused' || phase === 'lost'"
          type="button"
          class="flex items-center gap-1.5 px-3 py-1.5 text-sm font-semibold rounded-lg bg-n-alpha-2 text-n-slate-12 hover:bg-n-alpha-3"
          @click="
            openPushHelp({
              step: phase === 'lost' ? 'delivery' : 'subscribe',
              detail: devices.find(device => !device.ok)?.error || '',
            })
          "
        >
          <Icon icon="i-lucide-circle-help" class="size-4" />
          {{ t('OUTSIDER_PUSH.CALL_TEST.HOW_FIX') }}
        </button>
        <button
          v-if="finished"
          type="button"
          class="flex items-center gap-1.5 px-3 py-1.5 text-sm font-semibold rounded-lg bg-n-alpha-2 text-n-slate-12 hover:bg-n-alpha-3 disabled:opacity-60"
          :disabled="isStarting"
          @click="start"
        >
          <Icon icon="i-lucide-rotate-ccw" class="size-4" />
          {{ t('OUTSIDER_PUSH.CALL_TEST.AGAIN') }}
        </button>
        <button
          type="button"
          class="px-2 py-1.5 text-sm font-medium text-n-slate-11 hover:underline"
          @click="reset"
        >
          {{ t('OUTSIDER_PUSH.CALL_TEST.DISMISS') }}
        </button>
      </div>
    </div>
  </div>
</template>
