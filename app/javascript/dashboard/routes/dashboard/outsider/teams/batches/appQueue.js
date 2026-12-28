// OUTSIDER (fotos em lote): no app Somos Chat 1.5 em diante, as fotos ficam com o próprio app e o Android manda, mesmo com o
// app fechado ou depois de ficar sem sinal (PhotoQueue, no app). A página só entrega as fotos e mostra o andamento.
// No navegador e no app antigo quem manda é a página (batchStore).

// múltiplo de 3, para os pedaços em base64 se juntarem sem sobra
const CHUNK = 768 * 1024;

const bridge = () => window.SomosApp;
export const hasAppQueue = () => !!bridge()?.photosReady;

// do app 1.6 em diante, o próprio app copia as fotos da galeria assim que são escolhidas: quando a pessoa toca em mandar,
// elas já estão com ele, e sair do app na mesma hora não para o envio. Devolve o nome da seleção, ou '' quando os arquivos
// não são os da última escolha (colados ou compartilhados): aí seguem pelo caminho de sempre (giveToApp)
export const pickInApp = files =>
  bridge()?.photosPicked?.(JSON.stringify(files.map(file => file.size))) || '';
export const forgetPick = pick => bridge()?.photosForget?.(pick);
// meta: { accountId, userId, threadId, quick, payload, sources: [{ pick, index }] }, uma origem por foto
export const sendPicked = (key, meta) =>
  !!bridge()?.photosSend?.(key, JSON.stringify(meta));

const toBase64 = blob =>
  new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(reader.result.split(',')[1] || '');
    reader.onerror = () => reject(reader.error);
    reader.readAsDataURL(blob);
  });

const givePhoto = async (key, number, file, start = 0) => {
  const piece = await toBase64(file.slice(start, start + CHUNK));
  if (!bridge().photoChunk(key, number, piece, start === 0)) return false;
  return start + CHUNK < file.size
    ? givePhoto(key, number, file, start + CHUNK)
    : true;
};

// entrega as fotos ao app; false: não couberam ou não deu para ler, e a página manda
export const giveToApp = async ({ key, photos, meta, signal }) => {
  try {
    const all = await [...photos].reduce(
      async (before, [number, file]) =>
        (await before) && !signal.aborted && givePhoto(key, number, file),
      Promise.resolve(true)
    );
    if (all && !signal.aborted)
      return bridge().photosReady(key, JSON.stringify(meta));
  } catch {
    // segue abaixo
  }
  bridge().photosCancel(key);
  return false;
};

// os envios que ainda têm foto no celular: [{ key, client_key, account_id, user_id, thread_id, caption, total, left, state,
// error, batch, created_at }]; state: queued, uploading, no_signal, login ou failed
export const appBatches = () => {
  try {
    return JSON.parse(bridge().photosState());
  } catch {
    return [];
  }
};

export const retryInApp = key => bridge().photosRetry(key);
export const cancelInApp = key => bridge().photosCancel(key);
