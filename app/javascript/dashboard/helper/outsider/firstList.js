// OUTSIDER: a lista de conversas é o que a pessoa espera ver ao abrir o painel. No original ela só era pedida depois do login
// e da montagem da tela, junto com uns 25 pedidos que a primeira tela não usa (limites, portais, CRM, ERP…), e disputava o
// servidor com eles. Aqui ela passa na frente:
//  - é pedida já na abertura, junto com o login: a mesma lista com que o painel abriu da última vez neste aparelho;
//  - os pedidos que podem esperar só saem quando ela chega.
import Auth from 'dashboard/api/auth';
import ConversationApi from 'dashboard/api/inbox/conversation';

const LAST_KEY = 'outsider:primeira-lista';
const FRESH_FOR = 10000;
// se a lista demorar mais que isto, os outros pedidos não esperam mais por ela
const WAIT_LIMIT = 2500;

const HOME = /^\/app\/accounts\/\d+\/dashboard\/?$/;
const CONVERSATIONS =
  /\/accounts\/\d+\/(dashboard|conversations|inbox|label|team|custom_view|mentions|participating|unattended)\b/;
const CAN_WAIT =
  /\/accounts\/\d+\/(agents|captain|custom_attribute_definitions|custom_filters\?filter_type=contact|dashboard_apps|limits|notifications\/unread_count|portals|outsider\/(announcements|apps|crm|erp|push|teams_threads|transfer_requests))(\/|\?|$)/;
const CACHE_KEYS = /\/cache_keys$/;

export const opensInConversations = () =>
  CONVERSATIONS.test(window.location.pathname);

let announce = null;
export const listArrived = new Promise(resolve => {
  announce = resolve;
});

// ---------- a lista da última vez ----------
let early = null;
let isFirst = true;

const lastList = () => {
  try {
    return JSON.parse(localStorage.getItem(LAST_KEY)) || {};
  } catch {
    return {};
  }
};

const remember = question => {
  const path = window.location.pathname;
  if (!isFirst || !HOME.test(path)) return;
  try {
    localStorage.setItem(LAST_KEY, JSON.stringify({ path, question }));
  } catch {
    // sem espaço ou navegação anônima: a próxima abertura só não ganha o adiantamento
  }
};

const askEarly = () => {
  const { path, question } = lastList();
  if (path !== window.location.pathname) return;

  const answer = ConversationApi.get(JSON.parse(question));
  answer.catch(() => {}); // quem usar a resposta trata a falha
  early = { question, answer, askedAt: Date.now() };
};

// A lista de conversas com estes filtros, aproveitando a que já estiver a caminho
export const fetchList = filters => {
  const question = JSON.stringify(filters);
  const asked = early;
  early = null;
  remember(question);
  isFirst = false;

  const isUseful =
    asked?.question === question && Date.now() - asked.askedAt < FRESH_FOR;
  return isUseful ? asked.answer : ConversationApi.get(filters);
};

export const announceList = () => announce();

// ---------- a vez de cada pedido ----------
const letListGoFirst = axios => {
  const queue = axios.interceptors.request.use(config => {
    const canWait = config.method === 'get' && CAN_WAIT.test(config.url);
    return canWait ? listArrived.then(() => config) : config;
  });
  listArrived.then(() => axios.interceptors.request.eject(queue));
  setTimeout(announce, WAIT_LIMIT);
};

// caixas, etiquetas e times perguntam a mesma coisa ao mesmo tempo: vai uma pergunta só
const shareCacheKeys = axios => {
  const { get } = axios;
  let asking = null;
  axios.get = (url, config) => {
    if (!CACHE_KEYS.test(url)) return get(url, config);
    asking ||= get(url, config).finally(() => {
      asking = null;
    });
    return asking;
  };
};

export const setupFirstList = axios => {
  shareCacheKeys(axios);
  if (!Auth.hasAuthCookie() || !opensInConversations()) {
    announce();
    return;
  }
  letListGoFirst(axios);
  askEarly();
};
