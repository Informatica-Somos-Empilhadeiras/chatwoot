// OUTSIDER (fotos em lote): os envios de fotos da conversa aberta. Enquanto um envio anda, as mensagens dele ficam no cartão
// (TeamsBatchCard), não soltas na conversa; quando termina, viram o álbum de sempre, com "34 fotos no Teams ✓".
import { computed, onMounted } from 'vue';
import { useMapGetter } from 'dashboard/composables/store';
import {
  batchState,
  discardBatch,
  loadBatches,
  resend,
  sendArrived,
  sendPhotos,
} from './batchStore';

const GOING = ['preparing', 'uploading', 'sending'];

export const useTeamsBatches = thread => {
  const accountId = useMapGetter('getCurrentAccountId');
  const userId = useMapGetter('getCurrentUserID');

  const all = computed(() =>
    batchState.list.filter(card => card.threadId === thread.id)
  );
  const cards = computed(() =>
    all.value.filter(card => [...GOING, 'failed'].includes(card.status))
  );
  const idsIn = statuses =>
    new Set(
      all.value
        .filter(card => statuses.includes(card.status))
        .flatMap(card => card.messageIds)
    );
  const hiddenIds = computed(() => idsIn(GOING));
  const doneIds = computed(() => idsIn(['done']));
  // de que envio é cada mensagem: as fotos de um envio formam um álbum só, até as que foram depois ("Tentar de novo")
  const batchOf = computed(
    () =>
      new Map(
        all.value.flatMap(card => card.messageIds.map(id => [id, card.key]))
      )
  );

  // as últimas pastas usadas nesta conversa, para completar uma delas sem digitar o nome de novo
  const folders = computed(() =>
    [
      ...new Set(
        all.value
          .map(card => card.folder)
          .filter(Boolean)
          .reverse()
      ),
    ].slice(0, 3)
  );

  const send = ({ photos, picks, caption, folder, quoteId, replyTo }) =>
    sendPhotos({
      threadId: thread.id,
      accountId: accountId.value,
      userId: userId.value,
      photos,
      picks,
      caption,
      folder,
      quoteId,
      replyTo,
    });

  onMounted(() => loadBatches(thread.id));

  return {
    batchOf,
    cards,
    hiddenIds,
    doneIds,
    folders,
    send,
    resend,
    sendArrived,
    discard: discardBatch,
  };
};
