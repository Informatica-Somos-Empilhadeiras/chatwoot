// OUTSIDER (fotos em lote): ao abrir o painel, continua o envio que ficou no meio quando o app foi fechado. O envio de fotos
// (batchStore) só é carregado quando há o que continuar, e depois da primeira tela.
import { appBatches, hasAppQueue } from './appQueue';
import { hasSaved } from './photoShelf';

const AFTER_FIRST_SCREEN = 3000;

export const resumeSavedPhotos = who => {
  if (!hasSaved() && !(hasAppQueue() && appBatches().length)) return;
  setTimeout(async () => {
    const { resumeBatches } = await import('./batchStore');
    resumeBatches(who);
  }, AFTER_FIRST_SCREEN);
};
