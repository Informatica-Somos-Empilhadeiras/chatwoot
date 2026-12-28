// OUTSIDER: os pontos da tela do passo a passo. O administrador aponta o ponto na própria tela ("Escolher na tela")
// e aqui vira { selector, text, label }: um seletor curto e estável (atributos data-*, id, aria-label) e, quando o
// elemento só se reconhece pelo texto (botões e abas), o texto dele. Assim o ponto continua achado depois de uma
// atualização que mude as classes. Também a tela de cada passo: o caminho dentro da conta (sem /app/accounts/1).

const STABLE_ATTRS = [
  'data-tour',
  'data-nav-module',
  'data-nav-app',
  'data-nav-group',
  'data-nav-section',
  'data-testid',
  'name',
];
const CLICKABLE =
  'button, a, [role="tab"], [role="button"], [role="menuitem"], [role="option"], input, select, textarea, label';
const MAX_TEXT = 60;
const AREA_LABEL = 'Área da tela';

// ---------- tela de cada passo ----------
const ACCOUNT_PATH = /^\/app\/accounts\/\d+\/?/;

export const relativePath = fullPath =>
  ACCOUNT_PATH.test(fullPath) ? fullPath.replace(ACCOUNT_PATH, '') : null;

export const absolutePath = (accountId, relative) =>
  `/app/accounts/${accountId}/${String(relative || '').replace(/^\/+/, '')}`;

// o mesmo caminho, sem olhar a busca (?x=) nem a barra no fim
export const samePath = (a, b) =>
  String(a || '')
    .split('?')[0]
    .replace(/\/+$/, '') ===
  String(b || '')
    .split('?')[0]
    .replace(/\/+$/, '');

const norm = value =>
  String(value || '')
    .replace(/\s+/g, ' ')
    .trim()
    .toLowerCase();

const firstLine = el =>
  String(el.innerText || el.textContent || '')
    .split('\n')
    .map(line => line.trim())
    .find(Boolean) || '';

const ownText = el =>
  // ícone do trilho do menu: o nome da área, não o número de não lidas
  (
    (el.matches('.onav-ri') && el.getAttribute('aria-label')) ||
    firstLine(el) ||
    el.getAttribute('aria-label') ||
    el.getAttribute('title') ||
    el.getAttribute('placeholder') ||
    ''
  ).slice(0, MAX_TEXT);

const esc = value =>
  window.CSS?.escape ? window.CSS.escape(value) : value.replace(/"/g, '\\"');

const isVisible = el => {
  if (!el?.getBoundingClientRect) return false;
  const rect = el.getBoundingClientRect();
  if (rect.width < 2 || rect.height < 2) return false;
  const style = window.getComputedStyle(el);
  return style.visibility !== 'hidden' && style.display !== 'none';
};

const stableId = id =>
  id && !/\d{3,}|^[a-f0-9-]{16,}$|^v-|^headlessui/i.test(id);

const attrSelector = el => {
  if (stableId(el.id)) return `#${esc(el.id)}`;
  const attr = STABLE_ATTRS.find(name => el.getAttribute(name));
  if (attr) return `[${attr}="${esc(el.getAttribute(attr))}"]`;
  return null;
};

// ancestral com seletor estável mais próximo (limita a busca pelo texto a uma parte da tela)
const scopeOf = el => {
  let node = el.parentElement;
  let depth = 0;
  while (node && node !== document.body && depth < 12) {
    const selector = attrSelector(node);
    if (selector) return selector;
    node = node.parentElement;
    depth += 1;
  }
  return '';
};

const pathSelector = el => {
  const parts = [];
  let node = el;
  while (node && node !== document.body && parts.length < 6) {
    const own = attrSelector(node);
    if (own) {
      parts.unshift(own);
      break;
    }
    const parent = node.parentElement;
    if (!parent) break;
    const tagName = node.tagName;
    const same = [...parent.children].filter(
      child => child.tagName === tagName
    );
    const tag = node.tagName.toLowerCase();
    parts.unshift(
      same.length > 1 ? `${tag}:nth-of-type(${same.indexOf(node) + 1})` : tag
    );
    node = parent;
  }
  return parts.join(' > ');
};

// o elemento que vale a pena destacar: o botão/link/aba em volta do clique (ou o próprio, se for grande)
export const targetOf = el => {
  if (!el || el === document.body) return null;
  const clickable = el.closest(CLICKABLE);
  if (clickable && isVisible(clickable)) return clickable;
  const stable = el.closest(STABLE_ATTRS.map(name => `[${name}]`).join(','));
  if (stable && isVisible(stable)) {
    const rect = stable.getBoundingClientRect();
    if (rect.width * rect.height < window.innerWidth * window.innerHeight * 0.5)
      return stable;
  }
  return el;
};

export const buildAnchor = el => {
  const target = targetOf(el);
  if (!target) return null;
  const clickable = target.matches(CLICKABLE);
  const label =
    (clickable || attrSelector(target) ? ownText(target) : '') || AREA_LABEL;
  // linha de um módulo do menu lateral: vale para o menu aberto e para o recolhido
  const navModule = target.parentElement?.getAttribute('data-nav-module');
  if (navModule)
    return {
      selector: `[data-nav-module="${esc(navModule)}"] > :first-child`,
      label,
    };
  // área do trilho sem um módulo principal (Aplicativos, Gestão)
  const navArea = target.parentElement?.getAttribute('data-nav-area');
  if (navArea)
    return {
      selector: `[data-nav-area="${esc(navArea)}"] > :first-child`,
      label,
    };
  // opção de um módulo do menu (aberto ou no quadro do menu recolhido): acha a opção nos dois jeitos e, quando ela
  // não está na tela (menu recolhido, módulo fechado), acende o ícone do módulo
  const navHost = target.closest('[data-nav-module], [data-nav-flyout]');
  const hostName =
    navHost?.getAttribute('data-nav-module') ||
    navHost?.getAttribute('data-nav-flyout');
  if (hostName && clickable) {
    const tag = target.tagName.toLowerCase();
    const name = esc(hostName);
    return {
      selector: `[data-nav-module="${name}"] ${tag}, [data-nav-flyout="${name}"] ${tag}`,
      text: ownText(target),
      label,
      fallback: `[data-nav-module="${name}"] > :first-child`,
      path: relativePath(target.getAttribute('href') || '') || undefined,
    };
  }
  const own = attrSelector(target);
  if (own) return { selector: own, label };

  const tag = target.tagName.toLowerCase();
  const aria = target.getAttribute('aria-label');
  const scope = scopeOf(target);
  const prefix = scope ? `${scope} ` : '';
  if (aria)
    return { selector: `${prefix}${tag}[aria-label="${esc(aria)}"]`, label };
  const text = ownText(target);
  if (text && target.matches(CLICKABLE))
    return { selector: `${prefix}${tag}`, text, label };
  return { selector: pathSelector(target), text: text || undefined, label };
};

export const findExact = anchor => {
  if (!anchor?.selector) return null;
  let list;
  try {
    list = [...document.querySelectorAll(anchor.selector)];
  } catch {
    return null;
  }
  list = list.filter(isVisible);
  if (anchor.text) {
    const wanted = norm(anchor.text);
    const exact = list.filter(el => norm(ownText(el)) === wanted);
    list = exact.length
      ? exact
      : list.filter(el => norm(ownText(el)).startsWith(wanted));
  }
  return list[0] || null;
};

export const findAnchor = anchor =>
  findExact(anchor) ||
  (anchor?.fallback ? findExact({ selector: anchor.fallback }) : null);

// módulo do menu de uma opção apontada (ex.: OutsiderErp para ERP > Orçamentos)
export const anchorModule = anchor =>
  anchor?.fallback?.match(/data-nav-module="([^"]+)"/)?.[1] || null;

// o módulo de uma opção ou da linha de um módulo (ex.: Relatórios, dentro da área Gestão)
const moduleOf = anchor =>
  anchorModule(anchor) ||
  anchor?.selector?.match(
    /^\[data-nav-module="([^"]+)"\] > :first-child$/
  )?.[1] ||
  // um aplicativo ("OutsiderMicrosoft-teams") e o bloco dos Canais
  anchor?.selector?.match(/^\[data-nav-app="([^"-]+)-/)?.[1] ||
  (anchor?.selector?.startsWith('[data-nav-group="Channels"]') &&
    'Conversation') ||
  null;

// Opção do menu que não está à vista: com o painel recolhido, abre o quadro da área como se o mouse estivesse em cima do
// ícone; com o painel aberto em outra área, mostra a área da opção só durante o passo. Também abre o grupo (ex.:
// "Etiquetas") em que a opção está. Devolve como desfazer (fecha o que abriu e devolve os grupos como estavam), ou null
// quando não há o que abrir.
export const revealNavOption = async (
  anchor,
  { closeFlyout, navPeek, navState }
) => {
  const name = moduleOf(anchor);
  if (!name || findExact(anchor)) return null;
  const area = document.querySelector(`[data-nav-modules~="${esc(name)}"]`);
  if (!area) return null;
  const collapsed = !document.querySelector('[data-nav-panel]');
  const rail = collapsed ? area.querySelector('button.onav-ri') : null;
  if (rail) rail.dispatchEvent(new MouseEvent('mouseenter'));
  else navPeek.module = name;

  const opened = {};
  const undo = () => {
    Object.entries(opened).forEach(([group, before]) => {
      if (before === undefined) delete navState.groups[group];
      else navState.groups[group] = before;
    });
    if (rail) closeFlyout();
    else navPeek.module = null;
  };
  const panelSelector = rail
    ? `[data-nav-flyout="${esc(area.getAttribute('data-nav-area'))}"]`
    : '[data-nav-panel]';
  for (let tries = 0; tries < 20 && !findExact(anchor); tries += 1) {
    const panel = document.querySelector(panelSelector);
    panel?.querySelectorAll('[data-nav-group]').forEach(section => {
      const group = section.getAttribute('data-nav-group');
      const header = section.querySelector('.onav-gh');
      if (header?.getAttribute('aria-expanded') === 'false') {
        if (!(group in opened)) opened[group] = navState.groups[group];
        navState.groups[group] = true;
      }
    });
    // eslint-disable-next-line no-await-in-loop
    await new Promise(resolve => {
      setTimeout(resolve, 60);
    });
  }
  return undo;
};

// as áreas do menu lateral (atalho no editor, sem precisar apontar)
export const menuAnchors = () =>
  [...document.querySelectorAll('[data-nav-area]')]
    .map(li => {
      const name = li.getAttribute('data-nav-module');
      const label = ownText(li.querySelector('.onav-ri'));
      const host = name
        ? `[data-nav-module="${esc(name)}"]`
        : `[data-nav-area="${esc(li.getAttribute('data-nav-area'))}"]`;
      return { label, anchor: { selector: `${host} > :first-child`, label } };
    })
    .filter(row => row.label);
