<script setup>
// OUTSIDER (fotos em lote): o andamento de um envio de fotos, no fim da conversa. Um balão com as fotos, a legenda e a barra
// (claro: chegou ao Chatwoot; escuro: já no OneDrive, de onde vão juntas numa mensagem); se alguma não foi, um cartão para
// tentar de novo ou descartar. Poucas fotos (batch.quick) aparecem como uma mensagem comum, com o relógio no lugar do ✓.
// As cores são as da área Teams (roxo no computador, verde no celular).
import { computed, onBeforeUnmount, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import TeamsTicks from '../TeamsTicks.vue';
import { timeOf } from '../helpers';

const props = defineProps({
  batch: { type: Object, required: true },
});
const emit = defineEmits(['retry', 'discard', 'sendArrived']);

const TILES = 4;
const { t } = useI18n();
const T = 'OUTSIDER_TEAMS_AREA.BATCH';

const failed = computed(
  () => props.batch.status === 'failed' && !props.batch.busy
);
const phase = computed(() =>
  props.batch.status === 'failed' ? 'uploading' : props.batch.status
);
// dá para cancelar enquanto as fotos não estão todas no servidor
const canCancel = computed(() =>
  ['preparing', 'uploading'].includes(props.batch.status)
);

const tiles = computed(() =>
  Array.from(
    { length: Math.min(props.batch.total, TILES) },
    (_, index) => props.batch.thumbs[index]?.url || ''
  )
);
const percent = value =>
  `${Math.round((100 * value) / Math.max(props.batch.total, 1))}%`;

const status = computed(() => {
  const { total, ready, uploaded, moved, waiting } = props.batch;
  if (phase.value === 'sending')
    return t(`${T}.${props.batch.folder ? 'TO_FOLDER' : 'SENDING'}`, {
      count: moved,
      total,
    });
  if (phase.value === 'preparing' && ready < total)
    return t(`${T}.PREPARING`, { count: ready, total });
  return waiting
    ? t(`${T}.WAITING_TURN`)
    : t(`${T}.UPLOADING`, { count: uploaded, total });
});
const isStuck = computed(
  () =>
    props.batch.offline ||
    props.batch.unstable ||
    props.batch.needsLogin ||
    props.batch.blocked
);
// o aparelho que escolheu as fotos parou de mandar: diz o que falta e deixa seguir sem elas
const QUIET = 60 * 1000;
const now = ref(Date.now());
let clock = null;
onMounted(() => {
  clock = setInterval(() => {
    now.value = Date.now();
  }, 10 * 1000);
});
onBeforeUnmount(() => clearInterval(clock));
const missing = computed(() => {
  const { elsewhere, appKey, status: step, updatedAt } = props.batch;
  if (!elsewhere || appKey || step !== 'uploading') return 0;
  if (now.value - new Date(updatedAt).getTime() < QUIET) return 0;
  return props.batch.total - props.batch.uploaded;
});
const notice = computed(() => {
  if (missing.value)
    return t(`${T}.ELSEWHERE`, { count: missing.value }, missing.value);
  if (props.batch.quick && !isStuck.value) return '';
  if (props.batch.needsLogin) return t(`${T}.LOGIN`);
  if (props.batch.blocked) return t(`${T}.APP_BLOCKED`);
  if (props.batch.appKey)
    return t(`${T}.${props.batch.offline ? 'APP_OFFLINE' : 'APP_SENDS'}`);
  if (props.batch.offline) return t(`${T}.OFFLINE`);
  if (props.batch.unstable) return t(`${T}.UNSTABLE`);
  if (phase.value === 'sending') return t(`${T}.SAFE`);
  return phase.value === 'uploading' ? t(`${T}.RESUMES`) : '';
});

// ---------- não foram ----------
const KNOWN_ERRORS = [
  'not_connected',
  'reconnect',
  'too_many_batches',
  'too_big',
  'file_too_big',
  'not_uploaded',
  'folder_name',
];
const reasonOf = ({ unreadable, error }) => {
  if (unreadable) return t(`${T}.ERRORS.UNREADABLE`);
  return KNOWN_ERRORS.includes(error)
    ? t(`${T}.ERRORS.${error.toUpperCase()}`)
    : '';
};
const failure = computed(() => {
  const { failed: count, sent, total, canRetry, unreadable } = props.batch;
  const where = canRetry ? 'KEPT' : 'NOT_HERE';
  const text = [
    sent ? t(`${T}.OTHERS_SENT`, { count: sent }, sent) : '',
    unreadable ? '' : t(`${T}.${where}`, { count }, count),
  ];
  return {
    title: t(`${T}.NOT_SENT`, { count, total }, count),
    text: text.filter(Boolean).join(' '),
    reason: reasonOf(props.batch),
  };
});

// descartar apaga as fotos guardadas: pede um segundo toque
const confirming = ref(false);
let timer = null;
const discard = () => {
  if (!confirming.value) {
    confirming.value = true;
    timer = setTimeout(() => {
      confirming.value = false;
    }, 4000);
    return;
  }
  clearTimeout(timer);
  confirming.value = false;
  emit('discard');
};
onBeforeUnmount(() => clearTimeout(timer));
</script>

<template>
  <div
    v-if="failed"
    class="self-end mt-2 tms-batch tms-batch--failed"
    data-teams-batch="failed"
  >
    <p class="flex items-center gap-2 mb-0 font-semibold text-n-ruby-11">
      <Icon icon="i-lucide-rotate-cw" class="size-5 shrink-0" />
      {{ failure.title }}
    </p>
    <p class="mt-1 mb-0 text-sm text-n-slate-11">
      {{ failure.text }}
      <span v-if="failure.reason" class="block mt-1">{{ failure.reason }}</span>
    </p>
    <div class="flex gap-2 mt-2.5">
      <button
        v-if="batch.canRetry"
        type="button"
        class="tms-batch__button tms-accent-bg"
        data-teams-batch-retry
        @click="emit('retry')"
      >
        {{ t(`${T}.RETRY`) }}
      </button>
      <button
        type="button"
        class="tms-batch__button"
        :class="confirming ? 'bg-n-ruby-9 text-white' : 'tms-soft'"
        data-teams-batch-discard
        @click="discard"
      >
        {{ confirming ? t(`${T}.DISCARD_CONFIRM`) : t(`${T}.DISCARD`) }}
      </button>
    </div>
  </div>

  <template v-else>
    <div
      class="self-end mt-2 tms-batch tms-mine"
      :class="{ 'is-quick': batch.quick }"
      :data-teams-batch="batch.status"
    >
      <div class="tms-batch__photos" :class="{ 'is-one': tiles.length === 1 }">
        <span
          v-for="(url, index) in tiles"
          :key="index"
          :class="{ 'is-wide': tiles.length === 3 && index === 0 }"
        >
          <img v-if="url" :src="url" alt="" />
          <Icon v-else icon="i-lucide-image" class="size-6" />
          <b v-if="index === TILES - 1 && batch.total > TILES">
            {{ `+${batch.total - TILES}` }}
          </b>
        </span>
        <button
          v-if="canCancel && (!batch.quick || isStuck || missing)"
          type="button"
          class="tms-batch__cancel"
          :aria-label="t(`${T}.CANCEL`)"
          :disabled="batch.busy"
          data-teams-batch-cancel
          @click="emit('discard')"
        >
          <Icon icon="i-lucide-x" class="size-5" />
        </button>
      </div>
      <p
        v-if="batch.caption"
        class="mt-1.5 mb-0 break-words whitespace-pre-wrap"
      >
        {{ batch.caption }}
      </p>
      <p
        v-if="batch.folder"
        class="flex items-center gap-1.5 mt-1.5 mb-0 font-semibold break-words"
        data-teams-batch-folder
      >
        <Icon icon="i-lucide-folder" class="size-4 shrink-0 text-n-amber-9" />
        {{ batch.folder }}
      </p>
      <template v-if="!batch.quick">
        <div class="tms-batch__bar">
          <i :style="{ width: percent(batch.uploaded) }" />
          <i :style="{ width: percent(batch.moved) }" />
        </div>
        <p class="mb-0 text-sm font-semibold tms-text" data-teams-batch-status>
          {{ batch.busy && canCancel ? t(`${T}.CANCELLING`) : status }}
        </p>
      </template>
      <span
        class="flex items-center justify-end gap-1 mt-1 text-[11px] text-n-slate-11"
      >
        {{ timeOf(batch.createdAt) }}
        <TeamsTicks v-if="batch.quick" state="sending" />
      </span>
    </div>
    <p v-if="notice" class="tms-batch__notice">{{ notice }}</p>
    <button
      v-if="missing && batch.uploaded"
      type="button"
      class="self-end mt-2 tms-batch__button tms-soft"
      :disabled="batch.busy"
      data-teams-batch-arrived
      @click="emit('sendArrived')"
    >
      {{ t(`${T}.SEND_ARRIVED`, { count: batch.uploaded }, batch.uploaded) }}
    </button>
  </template>
</template>

<style scoped>
.tms-batch {
  width: 19rem;
  max-width: 88%;
  flex: none;
  padding: 0.5rem;
  border-radius: 0.875rem;
  border-start-end-radius: 0.125rem;
  box-shadow: 0 1px 1px rgba(11, 20, 26, 0.13);
  color: rgb(var(--slate-12));
  font-size: 0.9375rem;
  line-height: 1.35;
}

.tms-batch--failed {
  padding: 0.75rem;
  background: rgb(var(--solid-1));
}

.tms-batch__photos {
  position: relative;
  display: grid;
  overflow: hidden;
  border-radius: 0.5rem;
  gap: 3px;
  grid-template-columns: 1fr 1fr;
}

.tms-batch__photos.is-one {
  grid-template-columns: 1fr;
}

/* uma foto só: inteira, do tamanho que a mensagem vai ter */
.is-quick .is-one > span {
  aspect-ratio: auto;
  min-height: 90px;
  max-height: 18rem;
}

.is-quick .is-one img {
  position: static;
  height: auto;
  max-height: 18rem;
}

.tms-batch__photos > span {
  position: relative;
  display: grid;
  aspect-ratio: 5 / 4;
  background: rgba(127, 127, 127, 0.2);
  color: rgb(var(--slate-10));
  place-items: center;
}

.tms-batch__photos > .is-wide {
  aspect-ratio: 5 / 2;
  grid-column: span 2;
}

.tms-batch__photos img {
  position: absolute;
  width: 100%;
  height: 100%;
  object-fit: cover;
}

.tms-batch__photos b {
  position: absolute;
  display: grid;
  width: 100%;
  height: 100%;
  background: rgba(11, 20, 26, 0.55);
  color: #fff;
  font-size: 1.625rem;
  font-weight: 600;
  place-items: center;
}

.tms-batch__cancel {
  position: absolute;
  top: 0.375rem;
  right: 0.375rem;
  display: grid;
  width: 2.25rem;
  height: 2.25rem;
  border-radius: 999px;
  background: rgba(11, 20, 26, 0.6);
  color: #fff;
  place-items: center;
}

.tms-batch__cancel:disabled {
  opacity: 0.5;
}

.tms-batch__bar {
  position: relative;
  overflow: hidden;
  height: 0.375rem;
  margin: 0.5rem 0 0.375rem;
  border-radius: 999px;
  background: rgba(127, 127, 127, 0.22);
}

.tms-batch__bar i {
  position: absolute;
  top: 0;
  bottom: 0;
  left: 0;
  border-radius: 999px;
  background: var(--tms-accent);
  opacity: 0.32;
  transition: width 0.4s;
}

.tms-batch__bar i:last-child {
  opacity: 1;
}

.tms-batch__notice {
  width: max-content;
  max-width: min(21rem, 92%);
  flex: none;
  align-self: center;
  padding: 0.5rem 0.875rem;
  margin: 0.625rem 0 0;
  border-radius: 0.75rem;
  background: #fff5c9;
  color: #6b5300;
  font-size: 0.8125rem;
  line-height: 1.4;
  text-align: center;
}

.dark .tms-batch__notice {
  background: #2f2a14;
  color: #f0d98a;
}

.tms-batch__button {
  min-height: 2.5rem;
  flex: 1;
  padding: 0 0.75rem;
  border-radius: 0.75rem;
  font-size: 0.875rem;
  font-weight: 600;
}
</style>
