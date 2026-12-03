// OUTSIDER: este navegador e o push novo. Pede a licença do navegador (só ao clicar em "Ativar"), assina o push com a
// chave do Chatwoot e guarda o aparelho com um nome ("Chrome · Windows"). O estado que as telas mostram fica em pushState.
// OUTSIDER (push no celular): a chave do servidor chega do Chatwoot já em bytes (Uint8Array, vueapp.html.erb) e a
// ativação a tratava como texto (atob): falhava em todo aparelho que ainda não tinha o push assinado, ou seja, em todo
// celular. Agora aceita os dois. E cada falha diz em que passo parou e o erro do navegador (PushActivationError): a tela
// mostra os passos para resolver naquele aparelho (PushHelp) e o administrador vê o motivo na Equipe.
import { reactive } from 'vue';
import OutsiderPushAPI from 'dashboard/api/outsider/push';
import { SERVICE_WORKER_OPTIONS, SERVICE_WORKER_URL } from './serviceWorker';

export const pushState = reactive({
  loaded: false,
  info: null,
  permission: 'default',
  supported: false,
  endpoint: null,
  // a última ativação que falhou neste aparelho: { step, detail }
  problem: null,
  // a janela "Como resolver" aberta (PushHelp): { step, detail }
  help: null,
});

// passos: install (iPhone sem o app na Tela de Início), unsupported, blocked, dismissed (fechou o pedido), worker
// (service worker), key (servidor sem chave), subscribe (o serviço de push do aparelho recusou), save, unknown
export class PushActivationError extends Error {
  constructor(step, cause) {
    super(step);
    this.step = step;
    this.detail = cause
      ? `${cause.name || 'Error'}: ${cause.message || cause}`.slice(0, 200)
      : '';
  }
}

// a chave pública do push (VAPID): bytes, como o Chatwoot manda, ou texto base64url
const serverKey = () => {
  const key = window.chatwootConfig?.vapidPublicKey;
  if (!key || typeof key !== 'string') return key ? new Uint8Array(key) : null;
  const padding = '='.repeat((4 - (key.length % 4)) % 4);
  const raw = atob((key + padding).replace(/-/g, '+').replace(/_/g, '/'));
  return Uint8Array.from([...raw].map(char => char.charCodeAt(0)));
};

// assinatura feita com outra chave (o servidor trocou as chaves): não recebe mais nada, assina de novo
const sameKey = (subscription, key) => {
  const current = subscription.options?.applicationServerKey;
  if (!current) return true;
  const bytes = new Uint8Array(current);
  return (
    bytes.length === key.length &&
    bytes.every((value, index) => value === key[index])
  );
};

const keyText = buffer =>
  btoa(String.fromCharCode.apply(null, new Uint8Array(buffer)))
    .replace(/\+/g, '-')
    .replace(/\//g, '_');

export const isSupported = () =>
  'serviceWorker' in navigator &&
  'PushManager' in window &&
  'Notification' in window;

// iPhone e iPad só recebem push com o Chatwoot na Tela de Início (regra da Apple)
export const isAppleMobile = () =>
  /iPhone|iPad|iPod/.test(navigator.userAgent) ||
  (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);

export const deviceLabel = () => {
  const ua = navigator.userAgent;
  let browser = 'Navegador';
  if (/Edg\//.test(ua)) browser = 'Edge';
  else if (/OPR\//.test(ua)) browser = 'Opera';
  else if (/Firefox\//.test(ua)) browser = 'Firefox';
  else if (/Chrome\//.test(ua)) browser = 'Chrome';
  else if (/Safari\//.test(ua)) browser = 'Safari';
  let system = '';
  if (/Android/.test(ua)) system = 'Android';
  else if (isAppleMobile()) system = 'iPhone';
  else if (/Windows/.test(ua)) system = 'Windows';
  else if (/Mac OS X/.test(ua)) system = 'Mac';
  else if (/Linux/.test(ua)) system = 'Linux';
  return system ? `${browser} · ${system}` : browser;
};

export const isStandalone = () =>
  window.matchMedia?.('(display-mode: standalone)').matches ||
  window.navigator.standalone === true;

// prazo para o navegador responder: o service worker pronto e o cadastro no serviço de push podiam esperar para
// sempre (sem rede, serviço do Google parado) e o botão ficava girando
const ANSWER_WAIT = 15000;
const inTime = promise => {
  let timer;
  const late = new Promise((_, reject) => {
    timer = setTimeout(() => {
      const error = new Error(`sem resposta em ${ANSWER_WAIT / 1000} s`);
      error.name = 'TimeoutError';
      reject(error);
    }, ANSWER_WAIT);
  });
  return Promise.race([promise, late]).finally(() => clearTimeout(timer));
};

// updateViaCache 'none': o navegador sempre confere o sw.js e o outsider-push-sw.js no servidor (sem cache),
// então a versão nova do aviso chega no próximo carregamento do Chatwoot (endereço em ./serviceWorker.js).
// OUTSIDER (push no celular): sem internet na hora o registro falha, mas o service worker que já está ativo serve
const registration = async () => {
  try {
    const registered = await navigator.serviceWorker.register(
      SERVICE_WORKER_URL,
      SERVICE_WORKER_OPTIONS
    );
    registered.update().catch(() => {});
  } catch (error) {
    if (!(await navigator.serviceWorker.getRegistration()))
      throw new PushActivationError('worker', error);
  }
  try {
    return await inTime(navigator.serviceWorker.ready);
  } catch (error) {
    throw new PushActivationError('worker', error);
  }
};

const saveDevice = async subscription => {
  try {
    const { data } = await OutsiderPushAPI.register({
      endpoint: subscription.endpoint,
      p256dh: keyText(subscription.getKey('p256dh')),
      auth: keyText(subscription.getKey('auth')),
      label: deviceLabel(),
    });
    pushState.info = data;
    pushState.endpoint = subscription.endpoint;
    pushState.problem = null;
    return data;
  } catch (error) {
    throw new PushActivationError('save', error);
  }
};

const subscribe = async () => {
  const key = serverKey();
  if (!key) throw new PushActivationError('key');
  const ready = await registration();
  try {
    const existing = await ready.pushManager.getSubscription();
    if (existing && sameKey(existing, key)) return existing;
    if (existing) await existing.unsubscribe();
    return await inTime(
      ready.pushManager.subscribe({
        userVisibleOnly: true,
        applicationServerKey: key,
      })
    );
  } catch (error) {
    throw new PushActivationError('subscribe', error);
  }
};

// guarda o problema para a tela (e para o administrador, menos o bloqueio, que já aparece como "Bloqueou")
const fail = error => {
  const problem =
    error instanceof PushActivationError
      ? { step: error.step, detail: error.detail }
      : {
          step: 'unknown',
          detail: String(error?.message || error).slice(0, 200),
        };
  pushState.problem = problem;
  if (problem.step !== 'blocked')
    OutsiderPushAPI.problem({ ...problem, label: deviceLabel() }).catch(
      () => {}
    );
  return problem;
};

// abre a janela com os passos para resolver neste aparelho (PushHelp); sem problema: como ativar
export const openPushHelp = (problem = null) => {
  pushState.help = problem || pushState.problem || { step: 'how', detail: '' };
};

export const loadPush = async () => {
  pushState.supported = isSupported();
  pushState.permission = pushState.supported
    ? Notification.permission
    : 'unsupported';
  try {
    const { data } = await OutsiderPushAPI.get();
    pushState.info = data;
  } finally {
    pushState.loaded = true;
  }
  return pushState.info;
};

// ao abrir o Chatwoot: com licença dada, garante que este aparelho está guardado (uma vez por sessão).
// OUTSIDER (push no celular): quem deu a licença e ficou sem o push (a falha da chave) ativa aqui, sem fazer nada; o
// que der errado fica em pushState.problem (o aviso amarelo mostra "Ver como resolver")
export const syncDevice = async () => {
  if (!pushState.supported || !window.chatwootConfig?.vapidPublicKey) return;
  if (Notification.permission === 'denied') {
    if (pushState.info?.permission !== 'denied')
      OutsiderPushAPI.permission('denied').catch(() => {});
    return;
  }
  if (Notification.permission !== 'granted') return;
  try {
    const subscription = await subscribe();
    pushState.endpoint = subscription.endpoint;
    const tail = subscription.endpoint.slice(-24);
    const known = (pushState.info?.devices || []).some(
      device => device.tail === tail
    );
    let done = false;
    try {
      done = sessionStorage.getItem('outsider_push_synced') === tail;
    } catch {
      done = false;
    }
    if (known && done) {
      pushState.problem = null;
      return;
    }
    await saveDevice(subscription);
    try {
      sessionStorage.setItem('outsider_push_synced', tail);
    } catch {
      // sem sessionStorage só repete na próxima vez
    }
  } catch (error) {
    fail(error);
  }
};

// botão "Ativar": a licença do navegador só pode ser pedida depois de um clique (e antes de qualquer espera: no iPhone
// o clique "vence" no primeiro await). Devolve null quando ativou ou o problema { step, detail } para a tela mostrar
// os passos (openPushHelp)
export const activatePush = async () => {
  try {
    if (!isSupported())
      throw new PushActivationError(
        isAppleMobile() && !isStandalone() ? 'install' : 'unsupported'
      );
    const permission = await Notification.requestPermission();
    pushState.permission = permission;
    if (permission !== 'granted') {
      OutsiderPushAPI.permission(permission).catch(() => {});
      throw new PushActivationError(
        permission === 'denied' ? 'blocked' : 'dismissed'
      );
    }
    await saveDevice(await subscribe());
    return null;
  } catch (error) {
    return fail(error);
  }
};

// voltou das configurações do aparelho (liberou ou bloqueou as notificações lá): confere de novo e ativa sozinho
let watching = false;
export const watchPermission = () => {
  if (watching || !isSupported()) return;
  watching = true;
  document.addEventListener('visibilitychange', () => {
    if (document.hidden || Notification.permission === pushState.permission)
      return;
    pushState.permission = Notification.permission;
    syncDevice();
  });
};

export const isThisDevice = device =>
  !!pushState.endpoint && pushState.endpoint.slice(-24) === device.tail;
