<script setup>
// OUTSIDER: o que a lista de conversas mostra enquanto a aba não tem a primeira página (linhas em cinza, no tamanho das
// de verdade) e quando a carga falha (aviso com "Tentar de novo").
import { useI18n } from 'vue-i18n';
import NextButton from 'dashboard/components-next/button/Button.vue';

defineProps({
  hasFailed: { type: Boolean, default: false },
});

const emit = defineEmits(['retry']);

const { t } = useI18n();

// larguras diferentes, para não parecer uma tabela
const ROWS = [
  ['w-2/5', 'w-4/5'],
  ['w-1/2', 'w-3/5'],
  ['w-1/3', 'w-2/3'],
  ['w-3/5', 'w-4/5'],
  ['w-2/5', 'w-1/2'],
  ['w-1/2', 'w-3/4'],
  ['w-1/3', 'w-3/5'],
  ['w-2/5', 'w-2/3'],
];
</script>

<template>
  <div
    v-if="hasFailed"
    role="alert"
    class="flex flex-col items-center gap-2 px-6 py-8 text-center"
  >
    <span class="i-lucide-cloud-off size-6 text-n-slate-10" />
    <p class="mb-1 text-sm text-n-slate-11">
      {{ t('OUTSIDER_WHATSAPP.LIST.FAILED') }}
    </p>
    <NextButton
      sm
      faded
      slate
      icon="i-lucide-rotate-cw"
      :label="t('OUTSIDER_WHATSAPP.LIST.RETRY')"
      @click="emit('retry')"
    />
  </div>
  <div
    v-else
    class="outsider-list-skeleton"
    :aria-label="t('OUTSIDER_WHATSAPP.LIST.LOADING')"
    role="status"
  >
    <div
      v-for="(row, index) in ROWS"
      :key="index"
      class="flex items-center gap-3 mx-2 my-px px-2.5 py-2"
    >
      <div class="rounded-full size-12 shrink-0 bg-n-alpha-2" />
      <div class="flex flex-col flex-1 min-w-0 gap-2.5">
        <div class="h-3 rounded-full bg-n-alpha-2" :class="row[0]" />
        <div class="h-2.5 rounded-full bg-n-alpha-2" :class="row[1]" />
      </div>
    </div>
  </div>
</template>

<style scoped>
/* só aparece se a resposta demorar mais que um piscar */
.outsider-list-skeleton {
  animation:
    outsider-skeleton-in 0.15s ease-out 0.12s backwards,
    outsider-skeleton-pulse 1.4s ease-in-out 0.3s infinite;
}

@keyframes outsider-skeleton-in {
  from {
    opacity: 0;
  }
}

@keyframes outsider-skeleton-pulse {
  50% {
    opacity: 0.55;
  }
}
</style>
