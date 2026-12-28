// OUTSIDER (fotos em lote): a foto que acabou de sair deste aparelho continua à mão. Quando a mensagem de verdade entra no
// lugar do cartão de envio (TeamsBatchCard), ela mostra esta cópia, sem piscar nem baixar da Microsoft o que já está aqui.
import { reactive } from 'vue';
import { mediaKey } from '../teamsMedia';

// só as últimas: cada uma ocupa a memória do celular
const MAX = 24;
const urls = reactive(new Map());

export const previewOf = key => urls.get(key);

// quando todas foram numa mensagem só, na ordem escolhida; senão não dá para saber qual é qual
export const keepPreviews = ({ messageIds, thumbs, total, sent }) => {
  if (messageIds.length !== 1 || sent !== total || thumbs.length !== total)
    return false;
  if (!thumbs.every(({ url }) => url?.startsWith('blob:'))) return false;
  thumbs.forEach(({ url }, index) =>
    urls.set(mediaKey({ id: messageIds[0] }, { index }), url)
  );
  [...urls.keys()].slice(0, Math.max(urls.size - MAX, 0)).forEach(key => {
    const url = urls.get(key);
    urls.delete(key);
    // depois que a tela trocar pela da Microsoft
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  });
  return true;
};
