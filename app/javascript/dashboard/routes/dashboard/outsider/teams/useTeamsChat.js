// OUTSIDER: tudo o que uma conversa aberta do Teams faz (1:1, grupo, chat de reunião ou canal em sequência), igual no
// computador (TeamsChatView) e no celular (phone/TeamsPhoneChat); cada um só desenha do seu jeito.
//  - as mensagens em linhas (teamsRows), rolando sozinha para a mais nova ou para "Mensagens novas";
//  - responder citando, reagir, ir até uma citação (buscando as páginas anteriores se for preciso);
//  - selecionar, encaminhar e baixar (useTeamsSelection); os ✓✓ (useTeamsSeen); as fotos em lote (batches/).
import { computed, nextTick, provide, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import TeamsGraphAPI from 'dashboard/api/outsider/teamsGraph';
import { useTeamsLongPress } from './useTeamsLongPress';
import { useTeamsDrop } from './useTeamsDrop';
import { useTeamsThread } from './useTeamsThread';
import { useTeamsSelection } from './useTeamsSelection';
import { useTeamsSeen } from './useTeamsSeen';
import { useTeamsBatches } from './batches/useTeamsBatches';
import { toRows } from './teamsRows';
import { viewerItems } from './teamsMedia';

const NEAR_BOTTOM = 160;
const MAX_PAGES = 20;

// scroller: a área que rola; composer: a caixa de escrever (focus e addFiles)
export const useTeamsChat = (props, { scroller, composer }) => {
  const { t } = useI18n();
  const { thread } = props;
  const currentUser = useMapGetter('getCurrentUser');
  const senderName = computed(() => currentUser.value?.name || '');
  const isSending = ref(false);
  const quoteTo = ref(null);
  // no canal: a publicação aberta sozinha com as respostas dela (graph_id)
  const openPost = ref(null);
  // "Mensagens novas" a partir do que chegou depois da última leitura (guardado ao abrir)
  const lastReadAt = thread.last_read_at ? new Date(thread.last_read_at) : null;

  // ---------- rolagem ----------
  const nearBottom = () => {
    const el = scroller.value;
    return (
      !el || el.scrollHeight - el.scrollTop - el.clientHeight < NEAR_BOTTOM
    );
  };
  const toBottom = () =>
    nextTick(() => {
      if (scroller.value)
        scroller.value.scrollTop = scroller.value.scrollHeight;
    });
  const scrollToNew = () =>
    nextTick(() => {
      const divider = scroller.value?.querySelector('[data-teams-new]');
      if (divider) divider.scrollIntoView({ block: 'center' });
      else toBottom();
    });

  const {
    items,
    more,
    isLoading,
    isLoadingOlder,
    load,
    loadOlder,
    send,
    retry,
  } = useTeamsThread(thread, {
    mode: props.channelMode ? 'flat' : null,
    onLoaded: scrollToNew,
    onIncoming: message => {
      const stick = nearBottom();
      const index = items.value.findIndex(item => item.id === message.id);
      if (index >= 0)
        items.value.splice(index, 1, { ...items.value[index], ...message });
      else items.value.push(message);
      if (stick) toBottom();
    },
  });

  const olderKeepingPlace = async () => {
    const el = scroller.value;
    const before = el?.scrollHeight || 0;
    await loadOlder();
    nextTick(() => {
      if (el) el.scrollTop = el.scrollHeight - before;
    });
  };

  // ---------- linhas ----------
  const batches = useTeamsBatches(thread);
  const showNames = computed(
    () => props.channelMode || thread.chat_type !== 'oneOnOne'
  );
  const visible = computed(() =>
    items.value.filter(
      item =>
        !batches.hiddenIds.value.has(item.id) &&
        (!openPost.value ||
          item.graph_id === openPost.value ||
          item.reply_to_graph_id === openPost.value)
    )
  );
  const firstNewId = computed(() => {
    if (!lastReadAt) return null;
    const found = items.value.find(
      item => !item.mine && new Date(item.sent_at) > lastReadAt
    );
    return found?.id || null;
  });
  const rows = computed(() =>
    toRows(visible.value, {
      firstNewId: firstNewId.value,
      openPost: openPost.value,
      batchOf: batches.batchOf.value,
      t,
    })
  );

  // respostas de cada publicação do canal, contadas nas mensagens carregadas: { graph_id: { count, last } }
  const replies = computed(() => {
    const found = {};
    if (props.channelMode)
      items.value.forEach(item => {
        if (!item.reply_to_graph_id || item.deleted) return;
        const post = item.reply_to_graph_id;
        const count = (found[post]?.count || 0) + 1;
        found[post] = { count, last: item.sent_at };
      });
    return found;
  });
  const postOf = graphId => items.value.find(item => item.graph_id === graphId);

  // ---------- ir até uma mensagem ----------
  const highlight = (id, extraClass = 'tms-flash') => {
    const el =
      scroller.value?.querySelector(`[data-teams-message="${id}"]`) ||
      scroller.value?.querySelector(`[data-teams-ids~="${id}"]`);
    if (!el) return false;
    el.scrollIntoView({ block: 'center', behavior: 'smooth' });
    el.classList.add(extraClass);
    setTimeout(() => el.classList.remove(extraClass), 1600);
    return true;
  };
  const jumpTo = quote => {
    const target = items.value.find(
      item => item.id === quote.message_id || item.graph_id === quote.graph_id
    );
    if (target) highlight(target.id);
  };
  // busca as páginas anteriores até `isThere` responder que sim
  const loadUntil = async isThere => {
    for (let page = 0; page < MAX_PAGES; page += 1) {
      if (isThere()) return true;
      if (!more.value) return false;
      // eslint-disable-next-line no-await-in-loop
      await loadOlder();
    }
    return isThere();
  };
  const jumpToMention = async mention => {
    openPost.value = null;
    await loadUntil(() => items.value.some(item => item.id === mention.id));
    await nextTick();
    highlight(mention.id, 'tms-mention-target');
  };
  const loadedIds = computed(() => items.value.map(item => item.id));

  // ---------- responder, reagir e mandar ----------
  const quoteTitle = quote =>
    quote.post
      ? t('OUTSIDER_TEAMS_AREA.QUOTE_POST', { name: quote.sender })
      : quote.sender;
  const answer = message => {
    quoteTo.value = message;
    composer.value?.focus();
  };
  const onReacted = updated => {
    const index = items.value.findIndex(item => item.id === updated.id);
    if (index >= 0)
      items.value.splice(index, 1, { ...items.value[index], ...updated });
  };
  const loadMembers = async () => {
    const { data } = await TeamsGraphAPI.members(thread.id);
    return data.payload;
  };

  // no canal, a resposta entra na publicação da mensagem citada; sem citação, vira publicação nova
  const target = () => {
    const quote = quoteTo.value;
    const post = quote?.reply_to_graph_id || quote?.graph_id || openPost.value;
    return { quoteId: quote?.id, replyTo: props.channelMode ? post : null };
  };
  const onSend = async ({ content, files }) => {
    isSending.value = true;
    const payload = { content, files, ...target() };
    quoteTo.value = null;
    const message = await send(payload);
    isSending.value = false;
    if (message && !items.value.some(item => item.id === message.id)) {
      items.value.push(message);
      toBottom();
    }
  };

  // fotos da galeria ou da câmera, ou mais do que cabem numa mensagem: a grade de escolha (TeamsBatchPicker), { files, text }
  const photosToSend = ref(null);
  const targetName = computed(() =>
    thread.kind === 'channel'
      ? `# ${thread.title} · ${thread.team_name || ''}`
      : thread.title || t('OUTSIDER_TEAMS_AREA.UNTITLED')
  );
  const onSendPhotos = ({ photos, picks, caption, folder }) => {
    const { quoteId, replyTo } = target();
    quoteTo.value = null;
    photosToSend.value = null;
    composer.value?.clear();
    batches.send({ photos, picks, caption, folder, quoteId, replyTo });
  };
  // o cartão de um envio novo aparece no fim, cresce quando muda de etapa e, quando termina, dá lugar ao álbum
  watch(
    () => batches.cards.value.map(card => card.status),
    (now, before) => {
      if (now.length > before.length || nearBottom()) toBottom();
    }
  );
  // terminou e a mensagem não veio pelo aviso (a conexão ao vivo caiu no meio): busca de novo
  watch(batches.doneIds, ids => {
    if (isLoading.value || !items.value.length) return;
    const loaded = new Set(items.value.map(item => item.id));
    if ([...ids].some(id => id > items.value[0].id && !loaded.has(id))) load();
  });

  const placeholder = computed(() => {
    if (props.channelMode)
      return quoteTo.value || openPost.value
        ? t('OUTSIDER_TEAMS_AREA.WRITE_REPLY')
        : t('OUTSIDER_TEAMS_AREA.WRITE_POST');
    return thread.chat_type === 'oneOnOne'
      ? t('OUTSIDER_TEAMS_AREA.WRITE_TO', { name: thread.title })
      : t('OUTSIDER_TEAMS_AREA.WRITE_GROUP');
  });

  // ---------- selecionar, encaminhar e baixar ----------
  const selection = useTeamsSelection(thread, items);

  // o visualizador de fotos/vídeos (TeamsAttachments) recebe tudo o que está carregado no chat e as ações daqui
  provide('teamsMedia', {
    items: computed(() =>
      viewerItems(items.value, t('OUTSIDER_TEAMS_AREA.YOU'))
    ),
    jump: id => highlight(id),
    forward: id => selection.openForward([id]),
  });

  // ---------- ✓✓ ----------
  const seen = useTeamsSeen(thread, items);
  // no álbum valem as mensagens todas: só fica azul quando viram a última
  const ticksOf = row =>
    seen.stateOf(
      row.group.find(message => message.status !== 'sent') ||
        row.group[row.group.length - 1]
    );
  const seenNames = row =>
    seen
      .detailsOf(row.group[row.group.length - 1])
      .seen.map(person => person.name);

  // ---------- celular: segurar o dedo no balão abre o menu da mensagem (TeamsMessageSheet) ----------
  const sheetFor = ref(null);
  const press = useTeamsLongPress(key => {
    if (!selection.selecting.value) sheetFor.value = key;
  });
  const sheetRow = computed(() =>
    sheetFor.value ? rows.value.find(row => row.key === sheetFor.value) : null
  );

  // soltar arquivos em qualquer lugar da conversa anexa na caixa de escrever
  const { dragging, dropHandlers } = useTeamsDrop(
    list => composer.value?.addFiles(list),
    () => props.canWrite && !selection.selecting.value
  );

  watch(openPost, () => {
    quoteTo.value = null;
    selection.cancelSelect();
    toBottom();
  });

  return {
    ...selection,
    answer,
    batches,
    dragging,
    dropHandlers,
    highlight,
    isLoading,
    isLoadingOlder,
    isSending,
    items,
    jumpTo,
    jumpToMention,
    loadMembers,
    loadedIds,
    loadUntil,
    more,
    olderKeepingPlace,
    onReacted,
    onSend,
    onSendPhotos,
    openPost,
    photosToSend,
    placeholder,
    postOf,
    press,
    quoteTitle,
    quoteTo,
    replies,
    retry,
    rows,
    seen,
    seenNames,
    senderName,
    sheetFor,
    sheetRow,
    showNames,
    targetName,
    ticksOf,
  };
};
