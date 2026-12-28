// OUTSIDER: peça da tela que vem num arquivo à parte, buscado só quando precisa, para o painel abrir leve. Serve às peças do
// Chatwoot (a lista está em vite.outsider.ts, sem mexer nos arquivos dele) e às do módulo outsider. Quando buscar:
//  - 'chat': peça da conversa aberta. No computador vem junto com o arquivo principal, quando o painel abre nas conversas; no
//    celular a conversa fica fora da tela, então vem depois da lista e só é montada quando a pessoa abre uma;
//  - 'quiet': sozinha, depois que a primeira tela terminou de carregar e o aparelho está parado;
//  - 'use': só quando aparece na tela.
import { defineAsyncComponent, h, onUnmounted, ref, watch } from 'vue';
import { useRoute } from 'vue-router';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import {
  SMALL_SCREEN,
  useScreen,
} from 'dashboard/routes/dashboard/outsider/responsive/screen';
import { listArrived, opensInConversations } from './firstList';
import { goToNewVersion, insist, isMissingFile, tryLater } from './files';

// o tempo de a primeira tela terminar de carregar os dados
const QUIET_AFTER = 6000;
// se a peça demorar mais que isto, o espaço dela mostra que está vindo
const SLOW_AFTER = 600;

const waiting = [];
let isQuiet = false;

export const whenIdle = callback =>
  window.requestIdleCallback
    ? window.requestIdleCallback(callback, { timeout: 5000 })
    : setTimeout(callback, 200);

const fetchQuietly = fetchPart => whenIdle(() => fetchPart().catch(() => {}));

// com pouca rede, ou para quem pediu para economizar dados, só vem o que aparece na tela
const savesData = () => {
  const { saveData, effectiveType = '' } = navigator.connection || {};
  return !!saveData || effectiveType.endsWith('2g');
};

export const onQuiet = callback =>
  window.addEventListener('load', () => {
    if (!savesData()) setTimeout(callback, QUIET_AFTER);
  });

onQuiet(() => {
  isQuiet = true;
  waiting.splice(0).forEach(fetchQuietly);
});

const isListOnly = () =>
  window.innerWidth < SMALL_SCREEN &&
  !/\/conversations\/\d+/.test(window.location.pathname);

const schedule = (fetchPart, when) => {
  if (when === 'use') return;
  if (when === 'chat' && opensInConversations()) {
    if (isListOnly()) listArrived.then(() => fetchQuietly(fetchPart));
    else fetchPart().catch(() => {});
  } else if (isQuiet) fetchQuietly(fetchPart);
  else waiting.push(fetchPart);
};

// a pessoa está esperando por ela: com o sinal ruim continua tentando, em vez de deixar o lugar vazio
const onError = async (error, retry, fail, attempts) => {
  if (!isMissingFile(error)) fail();
  else if (!(await goToNewVersion(window.location.href)))
    tryLater(retry, attempts);
};

const waitingSpace = space => ({
  setup() {
    const isSlow = ref(false);
    const timer = setTimeout(() => {
      isSlow.value = true;
    }, SLOW_AFTER);
    onUnmounted(() => clearTimeout(timer));
    return () =>
      h('div', { class: space }, [
        isSlow.value &&
          h(Spinner, { class: 'mx-auto mt-[35vh] text-n-slate-10' }),
      ]);
  },
});

const onceOpened = Part => ({
  name: 'OutsiderOnceOpened',
  inheritAttrs: false,
  setup(_props, { attrs, slots }) {
    const route = useRoute();
    const { isSmallScreen } = useScreen();
    const isOpened = ref(false);
    watch(
      () => !isSmallScreen.value || !!route.params.conversation_id,
      isNow => {
        if (isNow) isOpened.value = true;
      },
      { immediate: true, flush: 'sync' }
    );
    return () => (isOpened.value ? h(Part, attrs, slots) : null);
  },
});

// `space`: classes do espaço que a peça ocupa, guardado enquanto ela não chega (a tela não pula)
export const lazyPart = (load, { when = 'use', space = '' } = {}) => {
  let loading = null;
  const fetchPart = () => {
    loading ||= insist(load).catch(error => {
      loading = null;
      throw error;
    });
    return loading;
  };
  schedule(fetchPart, when);

  const Part = defineAsyncComponent({
    loader: fetchPart,
    loadingComponent: space ? waitingSpace(space) : null,
    delay: 0,
    onError,
  });
  return when === 'chat' ? onceOpened(Part) : Part;
};
