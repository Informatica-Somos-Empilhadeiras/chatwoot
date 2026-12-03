<script setup>
// OUTSIDER (push no celular): janela "Como resolver" das notificações neste aparelho. Abre quando a ativação falha (com
// o passo em que parou e o erro do navegador), pelo "Ver como resolver" dos avisos e pelo teste da ligação com o app
// fechado (também o "Fazer aparecer na tela": o pop-up do aviso no celular). Mostra os passos do aparelho em que está
// aberta (Android com o app instalado ou no Chrome, com Samsung e Xiaomi, iPhone com ou sem o app na Tela de Início,
// computador) e "Tentar de novo". Fica em OutsiderGlobal.
import { computed, nextTick, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import {
  activatePush,
  isAppleMobile,
  isStandalone,
  pushState,
} from './pushDevice';

const { t } = useI18n();
const dialogRef = ref(null);
const isRetrying = ref(false);

const android = /Android/.test(navigator.userAgent);
const platform = computed(() => {
  if (isAppleMobile()) return isStandalone() ? 'IPHONE' : 'IPHONE_INSTALL';
  if (android) return isStandalone() ? 'ANDROID_APP' : 'ANDROID_CHROME';
  return 'DESKTOP';
});

const problem = computed(() => pushState.help);
const step = computed(() => (problem.value?.step || 'how').toUpperCase());
const steps = computed(() =>
  t(`OUTSIDER_PUSH.FIX.STEPS.${platform.value}`).split('\n')
);
// sem o que tentar de novo: falta instalar no iPhone, o navegador não tem push ou o servidor não tem a chave
const canRetry = computed(
  () =>
    platform.value !== 'IPHONE_INSTALL' &&
    !['INSTALL', 'UNSUPPORTED', 'KEY'].includes(step.value)
);

watch(problem, async value => {
  if (!value) return;
  await nextTick();
  dialogRef.value?.open();
});

const onClose = () => {
  pushState.help = null;
};

// o pedido de licença sai daqui mesmo (o toque em "Tentar de novo" vale como o clique que o navegador exige)
const retry = async () => {
  isRetrying.value = true;
  const next = await activatePush();
  isRetrying.value = false;
  if (next) {
    pushState.help = next;
    return;
  }
  dialogRef.value?.close();
  useAlert(t('OUTSIDER_PUSH.BANNER.DONE'));
};
</script>

<template>
  <Dialog
    ref="dialogRef"
    :title="t('OUTSIDER_PUSH.FIX.TITLE')"
    :description="t(`OUTSIDER_PUSH.FIX.WHY.${step}`)"
    :confirm-button-label="t('OUTSIDER_PUSH.FIX.RETRY')"
    :cancel-button-label="t('OUTSIDER_PUSH.FIX.CLOSE')"
    :show-confirm-button="canRetry"
    :is-loading="isRetrying"
    overflow-y-auto
    @confirm="retry"
    @close="onClose"
  >
    <div
      class="flex flex-col gap-3 text-sm text-n-slate-12"
      data-testid="push-help"
    >
      <b>{{ t('OUTSIDER_PUSH.FIX.STEPS_TITLE') }}</b>
      <ol class="flex flex-col gap-2 pl-5 mb-0 list-decimal">
        <li v-for="(line, index) in steps" :key="index">{{ line }}</li>
      </ol>
      <template v-if="android">
        <p class="p-3 mb-0 rounded-xl bg-n-alpha-2">
          {{ t('OUTSIDER_PUSH.FIX.SAMSUNG') }}
        </p>
        <p class="p-3 mb-0 rounded-xl bg-n-alpha-2">
          {{ t('OUTSIDER_PUSH.FIX.XIAOMI') }}
        </p>
      </template>
      <p
        v-if="problem?.detail"
        class="mb-0 text-xs break-words text-n-slate-11"
      >
        {{ t('OUTSIDER_PUSH.FIX.DETAIL', { detail: problem.detail }) }}
      </p>
    </div>
  </Dialog>
</template>
