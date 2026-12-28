// OUTSIDER: as mensagens de uma conversa do Teams em linhas prontas para a tela: separador de dia, "Mensagens novas", e em
// cada sequência da mesma pessoa a primeira (nome) e a última (foto, no celular). Fotos e vídeos seguidos da mesma pessoa
// entram na mesma linha (group), como o álbum do WhatsApp.
import { joinsAlbum } from './teamsMedia';
import { dayKey, dayLabel } from './helpers';

const RUN_GAP = 5 * 60 * 1000;

// no canal em sequência, cada resposta vem com a citação da publicação: respostas seguidas da mesma mostram uma vez só, e
// com a publicação aberta sozinha (openPost) ela já está no topo
const quoteOf = (last, message, openPost) =>
  message.quote?.post &&
  (openPost || last?.reply_to_graph_id === message.reply_to_graph_id)
    ? null
    : message.quote;

// batchOf: id da mensagem -> envio de fotos em lote de que ela faz parte (só os da própria pessoa)
const sameAlbum = (group, message, batchOf) => {
  const batch = batchOf?.get(message.id);
  return batch
    ? batch === batchOf.get(group[0].id)
    : joinsAlbum(group, message);
};

const sameRun = (last, message) =>
  !!last &&
  last.mine === message.mine &&
  last.sender_name === message.sender_name &&
  new Date(message.sent_at) - new Date(last.sent_at) < RUN_GAP;

export const toRows = (messages, { firstNewId, openPost, batchOf, t }) => {
  const rows = [];
  let lastDay = null;
  let last = null;
  messages.forEach(message => {
    const previous = rows[rows.length - 1];
    const day = dayKey(message.sent_at);
    if (
      previous?.type === 'message' &&
      day === lastDay &&
      message.id !== firstNewId &&
      sameAlbum(previous.group, message, batchOf)
    ) {
      previous.group.push(message);
      last = message;
      return;
    }
    if (day !== lastDay) {
      rows.push({
        type: 'day',
        key: `day-${day}`,
        ...dayLabel(message.sent_at, t),
      });
      lastDay = day;
      last = null;
    }
    if (message.id === firstNewId) {
      rows.push({ type: 'new', key: 'new' });
      last = null;
    }
    const quote = quoteOf(last, message, openPost) || null;
    const first = !!quote || !sameRun(last, message);
    if (!first) previous.last = false;
    rows.push({
      type: 'message',
      key: message.id,
      message,
      quote,
      group: [message],
      first,
      last: true,
    });
    last = message;
  });
  return rows;
};
