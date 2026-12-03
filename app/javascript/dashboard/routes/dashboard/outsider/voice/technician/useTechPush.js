// OUTSIDER (técnicos): o aviso de ligação deste aparelho (push). Usado no Perfil e no lembrete do Teclado: diz se está
// ativo, desligado, bloqueado ou se o iPhone precisa instalar o app antes, e ativa/testa com um toque.
// OUTSIDER (push no celular): FAILED = deu a licença e o push não ativou neste aparelho; a ativação que falhar abre os
// passos do aparelho com o erro (PushHelp) no lugar do "Não deu para ativar".
import { computed, onMounted, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import OutsiderPushAPI from 'dashboard/api/outsider/push';
import {
  activatePush,
  isAppleMobile,
  isSupported,
  loadPush,
  openPushHelp,
  pushState,
} from '../../push/pushDevice';
import { installState } from './installPrompt';

const subscribed = ref(null);

const checkSubscription = async () => {
  try {
    const registration = await navigator.serviceWorker?.getRegistration();
    subscribed.value = !!(await registration?.pushManager?.getSubscription());
  } catch {
    subscribed.value = false;
  }
};

export const useTechPush = () => {
  const { t } = useI18n();
  const working = ref(false);
  const apple = isAppleMobile();

  const pushStatus = computed(() => {
    if (!isSupported())
      return apple && !installState.installed ? 'INSTALL_FIRST' : 'UNSUPPORTED';
    if (pushState.permission === 'denied') return 'BLOCKED';
    if (subscribed.value === null) return 'CHECKING';
    if (pushState.permission === 'granted' && subscribed.value) return 'ACTIVE';
    return pushState.problem ? 'FAILED' : 'OFF';
  });

  // o aparelho ativou por outro caminho (voltou das configurações do celular, ou o aviso amarelo): confere de novo
  watch(() => pushState.endpoint, checkSubscription);

  onMounted(async () => {
    if (!isSupported()) return;
    try {
      await loadPush();
    } catch {
      // sem resposta: o botão Ativar continua funcionando
    }
    await checkSubscription();
  });

  const enablePush = async () => {
    working.value = true;
    const problem = await activatePush();
    await checkSubscription();
    working.value = false;
    if (problem) openPushHelp(problem);
    else useAlert(t('OUTSIDER_VOICE.TECH.PUSH.ENABLED'));
  };

  // bloqueado ou falhou: os passos deste aparelho
  const showHelp = () =>
    openPushHelp(
      pushStatus.value === 'BLOCKED' ? { step: 'blocked', detail: '' } : null
    );

  const testPush = async () => {
    try {
      await OutsiderPushAPI.test();
      useAlert(t('OUTSIDER_VOICE.TECH.PUSH.TEST_SENT'));
    } catch {
      useAlert(t('OUTSIDER_PUSH.ERROR'));
    }
  };

  return { pushStatus, working, enablePush, testPush, showHelp, apple };
};
