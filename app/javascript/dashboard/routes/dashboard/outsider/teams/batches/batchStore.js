// OUTSIDER (fotos em lote): os envios de fotos da pessoa para o Teams, vivos enquanto o painel estiver aberto (dá para trocar
// de conversa ou de tela). As fotos sobem para o Chatwoot 3 ao mesmo tempo, um envio por vez; sem sinal, espera e continua.
// Depois o servidor manda ao Teams num bloco só (Outsider::Teams::Batches) e o andamento chega por aviso ao vivo.
// O que ainda não subiu fica guardado no aparelho (photoShelf): se o app for fechado no meio, continua quando abrir.
// Poucas fotos leves (isQuick) vão num pedido só, e a conversa as mostra como uma mensagem comum, com o relógio.
// No app Somos Chat, quem sobe as fotos é o próprio app, até fechado (appQueue): aqui só aparece o andamento.
import { computed, reactive, watch } from 'vue';
import { emitter } from 'shared/helpers/mitt';
import getUuid from 'widget/helpers/uuid';
import TeamsGraphAPI from 'dashboard/api/outsider/teamsGraph';
import { reportUpload } from '../../app/nativeApp';
import { TEAMS_NOTICE } from '../teamsStore';
import * as appQueue from './appQueue';
import * as shelf from './photoShelf';
import { keepPreviews } from './sentPreviews';

const PARALLEL = 3;
// o mesmo limite do servidor (Outsider::Teams::Batches::QUICK)
export const QUICK = 4;
// com sinal fraco, muitos MB num pedido só recomeçariam do zero a cada queda
const QUICK_SIZE = 6 * 1024 * 1024;
// espera entre uma tentativa e outra (segundos)
const WAITS = [2, 4, 8, 15, 30];
// o servidor responde, mas o pedido não passa: depois disto a foto fica para "Tentar de novo", sem segurar as outras
const MAX_BLOCKED = 3;
const POLL = 3 * 1000;
const APP_POLL = 1000;
const KEEP = 7 * 24 * 3600 * 1000;
const LOCK = 'outsider-teams-fotos';

// cada envio na tela. status: preparing (deixando as fotos leves), uploading (do celular para o Chatwoot), sending (do
// Chatwoot para o Teams), failed, done e cancelled
export const batchState = reactive({ list: [] });

// o que só este aparelho tem de cada envio: as fotos que faltam subir (número -> arquivo) e como parar
const jobs = new Map();
const newJob = extra => {
  const controller = new AbortController();
  return {
    photos: new Map(),
    refused: new Set(),
    meta: null,
    prepared: null,
    controller,
    signal: controller.signal,
    ...extra,
  };
};

const cardOf = key => batchState.list.find(card => card.key === key);
const addCard = fields => {
  batchState.list.push({
    id: null,
    status: 'preparing',
    caption: '',
    // a pasta do Teams em que as fotos ficam
    folder: null,
    ready: 0,
    uploaded: 0,
    sent: 0,
    failed: 0,
    // já no OneDrive ou na pasta do canal, esperando a mensagem sair
    moved: 0,
    // as fotos que faltam estão em outro aparelho
    elsewhere: false,
    thumbs: [],
    messageIds: [],
    failedItems: [],
    canRetry: true,
    error: null,
    // outro envio está na frente
    waiting: false,
    offline: false,
    // poucas fotos: aparece como uma mensagem comum
    quick: false,
    // falhou mais de uma vez seguida, com sinal
    unstable: false,
    // fotos que o aparelho não deixou ler
    unreadable: 0,
    // a chave do envio que está com o app (appQueue)
    appKey: null,
    // o app espera a pessoa entrar de novo
    needsLogin: false,
    // a rede do celular responde no lugar do Chatwoot (VPN ligada, Wi-Fi com página de entrada)
    blocked: false,
    busy: false,
    createdAt: new Date().toISOString(),
    updatedAt: '',
    heardAt: Date.now(),
    ...fields,
  });
  return batchState.list[batchState.list.length - 1];
};

// no app do celular, o que ainda está saindo do aparelho segura o envio com a tela bloqueada
const leaving = computed(() =>
  batchState.list.filter(
    card => !card.appKey && ['preparing', 'uploading'].includes(card.status)
  )
);
const sumOf = field =>
  leaving.value.reduce((total, card) => total + card[field], 0);
watch([() => sumOf('uploaded'), () => sumOf('total')], ([uploaded, total]) =>
  reportUpload(uploaded, total)
);

const codeOf = error => error?.response?.data?.error || 'generic';

// ---------- um envio por vez ----------
let line = Promise.resolve();
const enqueue = action => {
  line = line.then(action).catch(() => {});
  return line;
};

// ---------- rede ----------
const hasNoAnswer = error => !error.response;
const isTemporary = error =>
  hasNoAnswer(error) ||
  [408, 429].includes(error.response.status) ||
  error.response.status >= 500;

// sem resposta pode ser falta de sinal ou um problema só daquele pedido: pergunta algo pequeno ao servidor para saber
const isServerThere = async () => {
  if (!navigator.onLine) return false;
  try {
    return (await fetch('/health', { cache: 'no-store' })).ok;
  } catch {
    return false;
  }
};

// acorda antes da hora quando o sinal volta ou quando a pessoa cancela
const pause = (seconds, signal) =>
  new Promise(resolve => {
    let timer = null;
    const wake = () => {
      clearTimeout(timer);
      window.removeEventListener('online', wake);
      signal.removeEventListener('abort', wake);
      resolve();
    };
    timer = setTimeout(wake, seconds * 1000);
    window.addEventListener('online', wake);
    signal.addEventListener('abort', wake);
  });

const checkStopped = signal => {
  if (signal.aborted) throw new DOMException('stopped', 'AbortError');
};

// sem sinal, tenta até voltar; erro do servidor ou pedido que não passa, só algumas vezes
const insist = async (
  card,
  signal,
  action,
  { tries = 0, errors = 0, blocked = 0 } = {}
) => {
  checkStopped(signal);
  try {
    const { data } = await action();
    Object.assign(card, { offline: false, unstable: false });
    return data;
  } catch (error) {
    checkStopped(signal);
    if (!isTemporary(error) || errors >= WAITS.length) throw error;
    const noAnswer = hasNoAnswer(error);
    const noSignal = noAnswer && !(await isServerThere());
    checkStopped(signal);
    const refusals = noAnswer && !noSignal ? blocked + 1 : blocked;
    if (refusals >= MAX_BLOCKED) throw error;
    Object.assign(card, { offline: noSignal, unstable: tries > 0 });
    await pause(WAITS[Math.min(tries, WAITS.length - 1)], signal);
    return insist(card, signal, action, {
      tries: tries + 1,
      errors: noAnswer ? errors : errors + 1,
      blocked: refusals,
    });
  }
};

// ---------- o que ficou guardado no aparelho ----------
const keepOnDevice = async job => {
  const { meta } = job;
  await shelf.saveBatch(meta);
  await [...job.photos.keys()].reduce(async (before, number) => {
    await before;
    if (job.photos.has(number))
      await shelf.savePhoto(meta.key, number, job.photos.get(number));
    // subiu enquanto era guardada
    if (!job.photos.has(number)) await shelf.dropPhoto(meta.key, number);
  }, Promise.resolve());
  if (jobs.get(meta.key) !== job || !job.meta) shelf.dropBatch(meta.key);
};

const forget = key => {
  const job = jobs.get(key);
  job?.controller.abort();
  jobs.delete(key);
  shelf.dropBatch(key);
};

// ---------- andamento ----------
let poll = null;
const refresh = async card => {
  try {
    const { data } = await TeamsGraphAPI.batch(card.id);
    // eslint-disable-next-line no-use-before-define
    apply(card, data);
  } catch {
    // o próximo aviso ou a próxima volta traz
  }
};
// o andamento vem por aviso; se ele não chegar (conexão ao vivo caiu), pergunta
const watchSending = () => {
  if (poll) return;
  poll = setInterval(() => {
    const sending = batchState.list.filter(card => card.status === 'sending');
    if (!sending.length) {
      clearInterval(poll);
      poll = null;
    }
    sending
      .filter(card => Date.now() - card.heardAt > POLL)
      .forEach(card => refresh(card));
  }, POLL);
};

// fotos que falharam no servidor por não terem saído deste aparelho (app fechado ou sem sinal por mais de 10 minutos)
const leftBehind = card => {
  const job = jobs.get(card.key);
  if (!job) return [];
  return card.failedItems.filter(
    number => job.photos.has(number) && !job.refused.has(number)
  );
};

// o servidor desistiu de um envio em que nada chegou por 10 minutos (sem sinal), mas as fotos ainda estão aqui
const gaveUp = (card, data) =>
  data.status === 'cancelled' &&
  data.total > 0 &&
  jobs.get(card.key)?.photos.size > 0;

const settle = card => {
  const job = jobs.get(card.key);
  if (['done', 'cancelled'].includes(card.status)) {
    forget(card.key);
    // a mensagem que entra no lugar do cartão mostra a mesma foto, sem esperar a Microsoft
    if (card.status === 'done' && card.quick && keepPreviews(card)) {
      card.thumbs = [];
      return;
    }
    card.thumbs.forEach(({ url }) => {
      if (url?.startsWith('blob:')) URL.revokeObjectURL(url);
    });
    card.thumbs = [];
    return;
  }
  if (card.status === 'sending') {
    watchSending();
    // está tudo no servidor
    if (job && !job.photos.size) shelf.dropBatch(card.key);
  }
  // eslint-disable-next-line no-use-before-define
  if (leftBehind(card).length && !card.busy) resend(card);
};

const apply = (card, data) => {
  // aviso atrasado não volta o andamento; envio de que o servidor desistiu começa de novo (run)
  if (data.updated_at < card.updatedAt || gaveUp(card, data)) return;
  Object.assign(card, {
    id: data.id,
    status: data.status,
    caption: data.caption || '',
    folder: data.folder,
    total: data.total,
    uploaded: data.stored,
    sent: data.sent,
    failed: data.failed,
    moved: data.moved,
    messageIds: data.message_ids,
    failedItems: data.failed_items,
    canRetry: data.can_retry || leftBehind(card).length > 0,
    error: data.error,
    updatedAt: data.updated_at,
    heardAt: Date.now(),
  });
  if (!card.thumbs.length)
    card.thumbs = data.thumbs.map(({ url }) => ({ url }));
  settle(card);
};

// ---------- subir as fotos ----------
const isReadable = async file => {
  try {
    await file.slice(0, 1).arrayBuffer();
    return true;
  } catch {
    return false;
  }
};

const uploadPhotos = async (card, job, numbers) => {
  const waiting = [...numbers];
  const next = async () => {
    const number = waiting.shift();
    if (number === undefined || job.signal.aborted) return;
    if (!(await isReadable(job.photos.get(number)))) {
      card.unreadable += 1;
      job.refused.add(number);
      await next();
      return;
    }
    try {
      const data = await insist(card, job.signal, () =>
        TeamsGraphAPI.sendBatchFile(card.id, number, job.photos.get(number), {
          signal: job.signal,
        })
      );
      job.photos.delete(number);
      shelf.dropPhoto(card.key, number);
      apply(card, data);
    } catch (error) {
      // 'closed': o servidor já seguiu com as que chegaram, ou o envio foi cancelado em outro aparelho
      if (codeOf(error) === 'closed') waiting.length = 0;
      else job.refused.add(number);
    }
    await next();
  };
  await Promise.all(Array.from({ length: PARALLEL }, next));
};

const fail = (card, job, error) => {
  if (job.signal.aborted) return;
  Object.assign(card, {
    status: 'failed',
    error: codeOf(error),
    failed: card.failed || card.total - card.sent,
    canRetry: card.unreadable < card.total,
    offline: false,
    unstable: false,
  });
};

const newKey = () => `${Date.now().toString(36)}-${getUuid()}`;

// as mesmas fotos num envio novo
const renew = (card, job) => {
  const key = newKey();
  jobs.delete(card.key);
  shelf.dropBatch(card.key);
  jobs.set(key, job);
  Object.assign(card, { key, id: null, updatedAt: '' });
  job.meta = {
    ...job.meta,
    key,
    payload: { ...job.meta.payload, client_key: key },
  };
  keepOnDevice(job);
};

// tudo num pedido só; repetir (a resposta se perdeu) não manda de novo. false: segue pelo caminho de sempre, uma por uma
const sendNow = async (card, job) => {
  const readable = await Promise.all([...job.photos.values()].map(isReadable));
  if (readable.includes(false)) return false;
  const data = await insist(card, job.signal, () =>
    TeamsGraphAPI.sendBatchNow(card.threadId, job.meta.payload, job.photos, {
      signal: job.signal,
    })
  );
  if (gaveUp(card, data)) return false;
  job.photos.clear();
  apply(card, data);
  return true;
};

// começa ou continua um envio (o servidor reconhece a chave e diz em que pé ele está)
const run = async (card, job) => {
  await job.prepared;
  const isWhole = job.photos.size === job.meta.payload.files.length;
  if (job.meta.quick && !card.id && isWhole && (await sendNow(card, job)))
    return;
  let data = await insist(card, job.signal, () =>
    TeamsGraphAPI.createBatch(card.threadId, job.meta.payload)
  );
  // cancelado enquanto o servidor respondia
  if (job.signal.aborted) {
    TeamsGraphAPI.discardBatch(data.id).catch(() => {});
    return;
  }
  apply(card, data);
  if (data.status === 'uploading') {
    await uploadPhotos(card, job, [...job.photos.keys()]);
    // nenhuma passou: não há o que mandar ao Teams, fica para "Tentar de novo"
    if (job.refused.size && !card.uploaded) throw new Error('nothing_sent');
    data = await insist(card, job.signal, () =>
      TeamsGraphAPI.finishBatch(card.id)
    );
    apply(card, data);
  }
  if (gaveUp(card, data)) {
    renew(card, job);
    await run(card, job);
  }
};

const start = (card, job) => {
  card.waiting = true;
  return enqueue(async () => {
    card.waiting = false;
    try {
      await run(card, job);
    } catch (error) {
      fail(card, job, error);
    }
  });
};

// ---------- as fotos que estão com o app ----------
let appPoll = null;
const showFromApp = (card, entry) => {
  Object.assign(card, {
    key: entry.client_key,
    offline:
      entry.state === 'no_signal' ||
      (entry.state === 'queued' && !navigator.onLine),
    needsLogin: entry.state === 'login',
    blocked: entry.state === 'blocked',
  });
  if (entry.batch) apply(card, entry.batch);
  // o servidor pode estar mandando as que chegaram, mas ainda há foto saindo do celular
  if (entry.state === 'failed')
    Object.assign(card, {
      status: 'failed',
      error: entry.error,
      failed: entry.left,
      canRetry: true,
    });
  else
    Object.assign(card, {
      status: 'uploading',
      uploaded: entry.total - entry.left,
    });
};
// a última foto saiu do celular: dali em diante o andamento é o do servidor
const leftApp = async card => {
  Object.assign(card, {
    appKey: null,
    offline: false,
    needsLogin: false,
    status: 'sending',
  });
  watchSending();
  if (card.id) await refresh(card);
  // eslint-disable-next-line no-use-before-define
  else await loadBatches(card.threadId);
};
const watchApp = () => {
  if (appPoll) return;
  appPoll = setInterval(() => {
    const cards = batchState.list.filter(card => card.appKey);
    if (!cards.length) {
      clearInterval(appPoll);
      appPoll = null;
      return;
    }
    const entries = appQueue.appBatches();
    cards.forEach(card => {
      const entry = entries.find(item => item.key === card.appKey);
      if (entry) showFromApp(card, entry);
      else leftApp(card);
    });
  }, APP_POLL);
};
const giveToApp = async (card, job) => {
  await job.prepared;
  const { key, payload, ...who } = job.meta;
  const given = await appQueue.giveToApp({
    key,
    photos: job.photos,
    meta: { ...who, payload },
    signal: job.signal,
  });
  if (!given) return false;
  jobs.delete(card.key);
  Object.assign(card, { appKey: key, status: 'uploading' });
  watchApp();
  return true;
};

// ---------- o que a tela chama ----------

const isQuick = files =>
  files.length <= QUICK &&
  files.every(file => file.type.startsWith('image/')) &&
  files.reduce((total, file) => total + file.size, 0) <= QUICK_SIZE;

// photos: [{ ready: Promise<{ file, thumb }>, prepare, source, info }], na ordem escolhida. source e info: a foto está com o
// app (appQueue.pickInApp), ready só serve para mostrar e prepare faz o arquivo para a página mandar, se o app não puder
export const sendPhotos = ({
  threadId,
  accountId,
  userId,
  photos,
  picks = [],
  caption,
  folder,
  quoteId,
  replyTo,
}) => {
  const key = newKey();
  const isSmall = photos.length <= QUICK;
  const card = addCard({
    key,
    threadId,
    caption,
    folder,
    total: photos.length,
    quick: isSmall,
  });
  const showPhoto = (number, { file, thumb }) => {
    if (card.status === 'cancelled') return;
    if (isSmall && thumb) {
      // na conversa ela aparece grande: a própria foto, não a miniatura
      URL.revokeObjectURL(thumb);
      card.thumbs[number] = { url: URL.createObjectURL(file) };
    } else if (number < 4) card.thumbs[number] = { url: thumb };
  };
  const metaOf = (files, quick) => ({
    key,
    accountId,
    userId,
    threadId,
    savedAt: Date.now(),
    quick,
    payload: {
      client_key: key,
      caption,
      folder,
      quote_id: quoteId,
      reply_to_graph_id: replyTo,
      files,
    },
  });

  // já estão com o app: ele manda, mesmo que a pessoa saia agora
  if (photos.every(photo => photo.source)) {
    const { savedAt, ...meta } = metaOf(
      photos.map(photo => photo.info),
      // ele deixa as fotos leves antes de mandar
      isSmall && photos.every(photo => photo.info.type.startsWith('image/'))
    );
    const sources = photos.map(photo => photo.source);
    if (appQueue.sendPicked(key, { ...meta, sources })) {
      photos.forEach((photo, number) =>
        photo.ready.then(result => showPhoto(number, result))
      );
      Object.assign(card, { appKey: key, status: 'uploading' });
      watchApp();
      return card;
    }
  }
  // o app não ficou com elas (outro arquivo no meio, sem espaço): a página lê e prepara
  picks.forEach(appQueue.forgetPick);

  const job = newJob();
  jobs.set(key, job);
  job.prepared = Promise.all(
    photos.map(async (photo, number) => {
      const result = await (photo.source ? photo.prepare() : photo.ready);
      const { file } = result;
      job.photos.set(number, file);
      card.ready += 1;
      showPhoto(number, result);
      return { name: file.name, size: file.size, type: file.type };
    })
  ).then(files => {
    job.meta = metaOf(files, isQuick(files));
    if (!appQueue.hasAppQueue()) keepOnDevice(job);
  });
  if (!appQueue.hasAppQueue()) start(card, job);
  else
    giveToApp(card, job).then(given => {
      if (given || job.signal.aborted) return;
      // sem espaço no celular, por exemplo: vai pela página
      keepOnDevice(job);
      start(card, job);
    });
  return card;
};

// "Mandar as que já chegaram": o resto está em outro aparelho e a pessoa não quer esperar por ele
export const sendArrived = async card => {
  card.busy = true;
  try {
    const { data } = await TeamsGraphAPI.finishBatch(card.id);
    card.elsewhere = false;
    apply(card, data);
  } catch {
    await refresh(card);
  } finally {
    card.busy = false;
  }
};

// "Tentar de novo": sobe as que ficaram neste aparelho e devolve todas as que falharam para a fila do servidor
export const resend = card => {
  if (card.appKey) {
    card.status = 'uploading';
    appQueue.retryInApp(card.appKey);
    return Promise.resolve();
  }
  if (!jobs.has(card.key)) jobs.set(card.key, newJob());
  const job = jobs.get(card.key);
  job.refused.clear();
  card.unreadable = 0;
  card.busy = true;
  return enqueue(async () => {
    try {
      // o servidor pode ter andado: vê em que pé está antes
      if (job.meta) await run(card, job);
      else await refresh(card);
      if (card.status !== 'failed') return;
      await uploadPhotos(
        card,
        job,
        card.failedItems.filter(number => job.photos.has(number))
      );
      apply(
        card,
        await insist(card, job.signal, () => TeamsGraphAPI.retryBatch(card.id))
      );
    } catch (error) {
      fail(card, job, error);
    } finally {
      card.busy = false;
    }
  });
};

// "Cancelar" enquanto sobe ou "Descartar" as que falharam. O servidor precisa saber (senão seguiria com as que chegaram):
// sem sinal, avisa quando voltar, mesmo que o app seja fechado
export const discardBatch = async card => {
  const job = jobs.get(card.key);
  if (card.appKey) {
    // o app apaga as fotos na hora e avisa o servidor quando houver sinal
    appQueue.cancelInApp(card.appKey);
    card.appKey = null;
    if (!card.id || card.offline) {
      card.status = 'cancelled';
      settle(card);
      return;
    }
  }
  job?.controller.abort();
  card.busy = true;
  if (job?.meta) shelf.saveBatch({ ...job.meta, id: card.id, cancelled: true });
  try {
    if (card.id) {
      const { signal } = new AbortController();
      apply(
        card,
        await insist(card, signal, () => TeamsGraphAPI.discardBatch(card.id))
      );
    } else {
      card.status = 'cancelled';
      settle(card);
    }
  } catch {
    // já estava indo para o Teams: não dá mais para cancelar
    if (card.id) await refresh(card);
  } finally {
    card.busy = false;
  }
};

// os envios de uma conversa que o servidor conhece (feitos aqui antes de recarregar a tela, ou em outro aparelho)
const known = new Set();
const addFromServer = data => {
  if (data.status === 'cancelled') return;
  const shown = batchState.list.find(
    item => item.key === data.client_key || item.id === data.id
  );
  // com foto ainda no app, quem conta é ele (watchApp)
  if (shown?.appKey) return;
  const card =
    shown ||
    addCard({
      key: data.client_key,
      threadId: data.thread_id,
      total: data.total,
      quick: data.total <= QUICK,
      createdAt: data.created_at,
    });
  if (!jobs.has(card.key)) card.elsewhere = true;
  apply(card, data);
};
export const loadBatches = async threadId => {
  known.add(threadId);
  try {
    const { data } = await TeamsGraphAPI.batches(threadId);
    data.payload.forEach(addFromServer);
  } catch {
    // sem a resposta a conversa abre igual
  }
};

const SERVED = ['sending', 'done'];
emitter.on(TEAMS_NOTICE, data => {
  if (data?.kind !== 'teams' || data.action !== 'batch' || !data.batch) return;
  const { batch } = data;
  const card = cardOf(batch.client_key);
  if (card?.appKey) {
    // chegaram todas: não espera a próxima volta do watchApp
    if (batch.stored < batch.total || !SERVED.includes(batch.status)) return;
    Object.assign(card, { appKey: null, offline: false, needsLogin: false });
  }
  if (card) apply(card, batch);
  else if (known.has(batch.thread_id)) addFromServer(batch);
});

// ---------- continuar o que ficou no meio quando o app foi fechado ----------
const resumeOne = async meta => {
  if (jobs.has(meta.key)) return;
  if (Date.now() - meta.savedAt > KEEP) {
    shelf.dropBatch(meta.key);
    return;
  }
  const photos = await shelf.savedPhotos(meta.key);
  const job = newJob({ photos, meta });
  jobs.set(meta.key, job);
  const { payload } = meta;
  const card =
    cardOf(meta.key) ||
    addCard({
      key: meta.key,
      threadId: meta.threadId,
      caption: payload.caption || '',
      folder: payload.folder,
      total: payload.files.length,
      quick: payload.files.length <= QUICK,
      createdAt: new Date(meta.savedAt).toISOString(),
    });
  if (meta.cancelled) {
    card.id = meta.id;
    discardBatch(card);
    return;
  }
  if (!card.thumbs.length)
    card.thumbs = [...photos.values()]
      .slice(0, 4)
      .filter(file => file.type.startsWith('image/'))
      .map(file => ({ url: URL.createObjectURL(file) }));
  Object.assign(card, { status: 'uploading', elsewhere: false });
  start(card, job);
};

let owner = false;
const resumeInApp = ({ accountId, userId }) => {
  appQueue
    .appBatches()
    .filter(item => item.account_id === accountId && item.user_id === userId)
    .forEach(item => {
      const card =
        cardOf(item.client_key) ||
        addCard({
          key: item.client_key,
          threadId: item.thread_id,
          caption: item.caption || '',
          folder: item.folder,
          total: item.total,
          quick: item.total <= QUICK,
          createdAt: new Date(item.created_at).toISOString(),
        });
      card.appKey = item.key;
      showFromApp(card, item);
    });
  watchApp();
};
export const resumeBatches = async ({ accountId, userId }) => {
  if (appQueue.hasAppQueue()) resumeInApp({ accountId, userId });
  const resume = async () => {
    const saved = await shelf.savedBatches();
    await Promise.all(
      saved
        .filter(meta => meta.accountId === accountId && meta.userId === userId)
        .map(resumeOne)
    );
  };
  if (owner || !navigator.locks) {
    await resume();
    return;
  }
  // com o painel aberto em duas abas, só uma continua (a trava dura enquanto ela estiver aberta)
  navigator.locks.request(LOCK, { ifAvailable: true }, async lock => {
    if (!lock) return;
    owner = true;
    await resume();
    await new Promise(() => {});
  });
};
