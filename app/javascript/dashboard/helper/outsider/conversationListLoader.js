// OUTSIDER: carga da lista de conversas, aba por aba.
//
// No original, uma falha (servidor lento, internet caindo) era ignorada e a rodinha ficava girando para sempre; a
// resposta atrasada de outra caixa ou filtro entrava na lista nova; e a aba recém-aberta mostrava, até a resposta chegar,
// as conversas que estavam na memória por causa da aba anterior. Aqui cada aba tem o seu estado (carregando, pronta ou com
// falha), tenta de novo sozinha e descarta o que chega tarde.
//
// Entra no lugar das ações de mesmo nome do Chatwoot (ver o fim de store/modules/conversations/index.js).
import { reactive } from 'vue';
import ConversationApi from 'dashboard/api/inbox/conversation';
import types from 'dashboard/store/mutation-types';
import { buildConversationList } from 'dashboard/store/modules/conversations/helpers/actionHelpers';
import { announceList, fetchList } from './firstList';

export const FILTERED_LIST = 'appliedFilters';

const RETRY_AFTER = [1000, 3000];
// quem demorou mais que isso para falhar está sobrecarregado: insistir só piora, quem decide é a pessoa
const SLOW_FAILURE = 8000;
// o total de cada aba, que vem junto com a página
const TOTALS = {
  me: 'mine_count',
  unassigned: 'unassigned_count',
  group: 'group_count',
};

// { me: { loading, ready, failed, pageSize }, unassigned: … }
const tabs = reactive({});
const pending = {};
let round = 0;

export const conversationTabState = key => tabs[key] || {};

const startOver = () => {
  round += 1;
  Object.keys(tabs).forEach(key => delete tabs[key]);
  Object.keys(pending).forEach(key => delete pending[key]);
};

const wait = ms =>
  new Promise(resolve => {
    setTimeout(resolve, ms);
  });

const insist = async (request, isWanted, delays = RETRY_AFTER) => {
  const startedAt = Date.now();
  try {
    return await request();
  } catch (error) {
    const refused = error.response && error.response.status < 500;
    const slow = Date.now() - startedAt > SLOW_FAILURE;
    if (refused || slow || !delays.length || !isWanted()) throw error;
    await wait(delays[0]);
    return insist(request, isWanted, delays.slice(1));
  }
};

// com o total em mãos, a última página é reconhecida sem pedir mais uma, vazia, ao servidor
const isLastPage = (key, page, { payload, meta }) => {
  const total = meta?.[TOTALS[key] || 'all_count'];
  if (!Number.isFinite(total)) return false;
  const before = page > 1 ? (page - 1) * tabs[key].pageSize : 0;
  return before + payload.length >= total;
};

const loadPage = ({ commit, dispatch }, key, params, request) => {
  if (pending[key]) return pending[key];

  const startedIn = round;
  const isWanted = () => startedIn === round;
  tabs[key] = { ...tabs[key], loading: true, failed: false };
  commit(types.SET_LIST_LOADING_STATUS);

  pending[key] = insist(request, isWanted)
    .then(data => {
      if (!isWanted()) return;
      if (params.page === 1) tabs[key].pageSize = data.payload.length;
      buildConversationList({ commit, dispatch }, params, data, key);
      if (isLastPage(key, params.page, data))
        dispatch('conversationPage/setEndReached', { filter: key });
      tabs[key].ready = true;
    })
    .catch(() => {
      if (isWanted()) tabs[key].failed = true;
    })
    .finally(() => {
      announceList();
      if (!isWanted()) return;
      tabs[key].loading = false;
      delete pending[key];
      if (Object.keys(pending).length) commit(types.SET_LIST_LOADING_STATUS);
      else commit(types.CLEAR_LIST_LOADING_STATUS);
    });
  return pending[key];
};

const loadTab = (context, filters) =>
  loadPage(context, filters.assigneeType, filters, async () => {
    const { data } = await fetchList(filters);
    return data.data;
  });

// Depois de uma queda de conexão (no celular, a cada vez que o app volta para a frente): tudo o que mudou no intervalo, em
// qualquer aba e situação. O original perguntava só pela aba aberta, então a conversa resolvida ou assumida por outra
// pessoa continuava na lista; e ainda marcava a lista como terminada, sem carregar o resto ao rolar.
const catchUp = async ({ commit, dispatch }, filters) => {
  try {
    const { data } = await ConversationApi.get({
      ...filters,
      assigneeType: 'all',
      status: 'all',
    });
    const onlyConversations = (action, ...args) =>
      /^conversation(Page|Stats)\//.test(action)
        ? undefined
        : dispatch(action, ...args);
    buildConversationList(
      { commit, dispatch: onlyConversations },
      filters,
      data.data
    );
    dispatch('conversationStats/get', filters);
  } catch {
    // a próxima reconexão tenta de novo
  }
};

export const conversationListActions = {
  fetchAllConversations(context) {
    const { conversationFilters: filters } = context.state;
    return filters.updatedWithin
      ? catchUp(context, filters)
      : loadTab(context, filters);
  },

  fetchFilteredConversations(context, params) {
    return loadPage(context, FILTERED_LIST, params, async () => {
      const { data } = await ConversationApi.filter(params);
      return data;
    });
  },

  // o mouse ou o dedo chegou na aba: a busca começa antes do clique
  prefetchConversationTab(context, filters) {
    const key = filters.assigneeType;
    const { hasEndReached } = context.rootState.conversationPage;
    if (!tabs[key] && !hasEndReached[key]) loadTab(context, filters);
  },

  emptyAllConversations({ commit }) {
    startOver();
    commit(types.EMPTY_ALL_CONVERSATION);
  },
};
