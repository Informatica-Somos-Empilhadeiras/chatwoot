// OUTSIDER (fotos em lote): as fotos que ainda não subiram ficam guardadas no aparelho (IndexedDB). Se o app for fechado no
// meio, o envio continua quando ele abrir de novo (batchStore). Cada foto sai daqui assim que chega ao servidor.
// `hasSaved` responde sem abrir o banco, para o painel só carregar o envio de fotos quando há o que continuar.
import { openDB } from 'idb';

const NAME = 'outsider-teams-fotos';

const database = () =>
  openDB(NAME, 1, {
    upgrade(db) {
      db.createObjectStore('batches', { keyPath: 'key' });
      db.createObjectStore('photos');
    },
  });

// sem IndexedDB (aba anônima, disco cheio) o envio só não sobrevive a fechar o app
const attempt = async (action, fallback = null) => {
  let db = null;
  try {
    db = await database();
    return await action(db);
  } catch {
    return fallback;
  } finally {
    db?.close();
  }
};

const mark = on => {
  try {
    if (on) localStorage.setItem(NAME, '1');
    else localStorage.removeItem(NAME);
  } catch {
    // sem localStorage: idem
  }
};
export const hasSaved = () => {
  try {
    return localStorage.getItem(NAME) === '1';
  } catch {
    return false;
  }
};

const range = key => IDBKeyRange.bound([key, 0], [key, Infinity]);

export const saveBatch = meta => {
  mark(true);
  return attempt(db => db.put('batches', meta));
};

export const savePhoto = (key, number, file) =>
  attempt(db => db.put('photos', file, [key, number]));

export const dropPhoto = (key, number) =>
  attempt(db => db.delete('photos', [key, number]));

export const dropBatch = key =>
  attempt(async db => {
    await db.delete('photos', range(key));
    await db.delete('batches', key);
    if (!(await db.count('batches'))) mark(false);
  });

export const savedBatches = () => attempt(db => db.getAll('batches'), []);

// Map: posição da foto -> arquivo
export const savedPhotos = key =>
  attempt(async db => {
    const keys = await db.getAllKeys('photos', range(key));
    const files = await db.getAll('photos', range(key));
    return new Map(keys.map(([, number], index) => [number, files[index]]));
  }, new Map());
