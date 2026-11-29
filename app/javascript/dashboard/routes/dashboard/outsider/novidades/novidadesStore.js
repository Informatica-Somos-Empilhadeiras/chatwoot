// OUTSIDER: estado das Novidades em todas as telas (ver app/services/outsider/announcements.rb):
// - a lista da pessoa e quantas são novas (pílula do menu);
// - a janela ao entrar (fila das novas com janela ligada; só fecha depois da última);
// - o passo a passo com foco que está rodando (TourOverlay.vue);
// - o rascunho do editor e o "Escolher na tela" (PickBar.vue), que sobrevivem à troca de tela.
import { reactive } from 'vue';
import AnnouncementsAPI from 'dashboard/api/outsider/announcements';

export const NOVIDADES_ROUTE = 'outsider_novidades';
export const NOVIDADES_EDIT_ROUTE = 'outsider_novidades_edit';
export const KINDS = ['novidade', 'melhoria', 'correcao', 'aviso'];

export const novidadesState = reactive({
  loaded: false,
  accountId: null,
  admin: false,
  items: [],
  unseen: 0,
  // janela ao entrar
  popup: { open: false, queue: [], index: 0, paused: false, preview: false },
  // passo a passo rodando
  tour: { active: false, item: null, index: 0, preview: false, returnTo: null },
  // editor (rascunho guardado enquanto o administrador escolhe um ponto em outra tela)
  editor: null,
  // "Escolher na tela": { stepIndex, mode: 'anchor' | 'route', returnTo, aiming }
  picker: null,
});

let loading = null;
let lastLoad = 0;

const replaceItem = item => {
  const index = novidadesState.items.findIndex(row => row.id === item.id);
  if (index >= 0) novidadesState.items.splice(index, 1, item);
  novidadesState.unseen = novidadesState.items.filter(row => row.fresh).length;
};

const openPopupIfNeeded = () => {
  const { popup } = novidadesState;
  if (popup.open) return;
  const queue = novidadesState.items.filter(item => item.popup);
  if (!queue.length) return;
  Object.assign(popup, {
    open: true,
    queue,
    index: 0,
    paused: false,
    preview: false,
  });
};

export const loadNovidades = async (accountId, { force = false } = {}) => {
  if (!accountId) return novidadesState;
  if (!force && novidadesState.loaded && novidadesState.accountId === accountId)
    return novidadesState;
  if (loading) return loading;
  loading = AnnouncementsAPI.list()
    .then(({ data }) => {
      Object.assign(novidadesState, {
        loaded: true,
        accountId,
        admin: !!data.admin,
        items: data.items || [],
        unseen: data.unseen || 0,
      });
      lastLoad = Date.now();
      openPopupIfNeeded();
      return novidadesState;
    })
    .catch(() => novidadesState)
    .finally(() => {
      loading = null;
    });
  return loading;
};

// ao voltar para a aba: no máximo a cada 5 minutos (novidade publicada enquanto a pessoa estava fora)
export const refreshNovidades = accountId => {
  if (Date.now() - lastLoad < 5 * 60 * 1000) return;
  loadNovidades(accountId, { force: true });
};

export const markSeen = async (item, { tour = false } = {}) => {
  if (!item?.id || novidadesState.popup.preview) return;
  if (item.seen && !item.fresh && (!tour || item.tour_done)) return;
  try {
    const { data } = await AnnouncementsAPI.seen(item.id, { tour });
    replaceItem(data.item);
  } catch {
    // sem rede: a janela volta na próxima entrada
  }
};

// ---------- janela ao entrar ----------
export const popupItem = () => {
  const { popup } = novidadesState;
  return popup.open ? popup.queue[popup.index] : null;
};

export const previewPopup = item => {
  Object.assign(novidadesState.popup, {
    open: true,
    queue: [item],
    index: 0,
    paused: false,
    preview: true,
  });
};

export const closePopup = () => {
  Object.assign(novidadesState.popup, {
    open: false,
    queue: [],
    index: 0,
    paused: false,
    preview: false,
  });
};

// ---------- passo a passo ----------
export const startTour = (item, { preview = false, returnTo = null } = {}) => {
  if (!item?.steps?.length) return;
  if (novidadesState.popup.open) novidadesState.popup.paused = true;
  Object.assign(novidadesState.tour, {
    active: true,
    item,
    index: 0,
    preview,
    returnTo,
  });
};

export const endTour = ({ done = false } = {}) => {
  const { tour, popup } = novidadesState;
  const { item, preview, returnTo } = tour;
  Object.assign(tour, {
    active: false,
    item: null,
    index: 0,
    preview: false,
    returnTo: null,
  });
  if (done && !preview) markSeen(item, { tour: true });
  if (popup.open) popup.paused = false;
  return returnTo;
};

// ---------- editor ----------
export const editorKey = id => String(id || 'nova');

export const API = AnnouncementsAPI;
