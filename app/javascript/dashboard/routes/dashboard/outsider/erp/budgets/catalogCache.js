// OUTSIDER: a lista inteira de produtos de cada unidade (Outsider::Erp::Catalog#all), carregada uma vez e guardada na
// memória da aba por 10 minutos. A busca do orçamento e da OS filtra aqui, sem ir ao ERP a cada letra; as gavetas pedem
// a lista assim que a unidade é escolhida, para ela já estar pronta na etapa das peças. Lista incompleta (unidade com
// produtos demais) ou erro: a busca volta a perguntar ao ERP.
import ErpAPI from 'dashboard/api/outsider/erp';

const TTL = 10 * 60 * 1000;
const RESULT_LIMIT = 50;
const MAX_WORDS = 5;
const entries = new Map();

// sem acento e em minúsculas, como o LIKE do MySQL compara
export const normalize = value =>
  String(value || '')
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase();

const prepare = data => ({
  complete: data.complete !== false,
  products: (data.products || []).map(product => ({
    ...product,
    searchName: normalize(product.descricao),
    searchFactory: normalize(product.fabrica),
  })),
});

// a mesma promessa para quem pedir junto; erro não fica guardado (a próxima busca tenta de novo)
export const loadCatalog = company => {
  if (!company) return Promise.reject(new Error('company'));
  const entry = entries.get(company);
  if (entry && Date.now() - entry.at < TTL) return entry.promise;
  const promise = ErpAPI.catalogAll(company).then(({ data }) => prepare(data));
  entries.set(company, { at: Date.now(), promise });
  promise.catch(() => entries.delete(company));
  return promise;
};

export const preloadCatalog = company => {
  if (company) loadCatalog(company).catch(() => {});
};

// número: o código exato primeiro, depois código de fábrica ou nome com ele; texto: todas as palavras no nome, ou o
// código de fábrica com o texto. A lista já vem em ordem alfabética.
export const filterCatalog = (list, query, limit = RESULT_LIMIT) => {
  const text = normalize(query).trim();
  if (!text) return list.slice(0, limit);
  if (/^\d{1,9}$/.test(text)) {
    const code = Number(text);
    const exact = list.filter(product => product.codigo === code);
    const others = list.filter(
      product =>
        product.codigo !== code &&
        (product.searchName.includes(text) ||
          product.searchFactory.includes(text))
    );
    return exact.concat(others).slice(0, limit);
  }
  const words = text.split(/\s+/).slice(0, MAX_WORDS);
  const found = [];
  for (let index = 0; index < list.length && found.length < limit; index += 1) {
    const product = list[index];
    if (
      words.every(word => product.searchName.includes(word)) ||
      product.searchFactory.includes(text)
    )
      found.push(product);
  }
  return found;
};
