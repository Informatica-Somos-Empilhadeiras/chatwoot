// OUTSIDER: cada tela do painel é um arquivo à parte, buscado quando a pessoa entra nela (ver vite.outsider.ts).
// Para ninguém esperar por isso:
//  - a tela do endereço aberto começa a vir junto com o login, e não depois dele;
//  - as telas que a pessoa costuma usar vêm sozinhas quando o computador ou o celular está parado;
//  - a tela de um link começa a vir quando o mouse ou o dedo chega nele.
// Com o sinal ruim, uma linha no topo mostra que a tela está vindo. Se não vier, a pessoa continua onde estava, com um aviso.
// E se o arquivo não existir mais (saiu uma versão nova com o painel aberto), a página recarrega já na tela pedida.
import { useAlert } from 'dashboard/composables';
import { goToNewVersion, isMissingFile } from './files';
import { onQuiet, whenIdle } from './parts';

const USED_KEY = 'outsider:telas';
const REMEMBER = 8;
const BAR_AFTER = 250;

// a tela que ainda é uma função é a que não foi buscada (o vue-router troca pela tela pronta)
const fetchScreens = async records => {
  const pending = records
    .flatMap(({ components }) => Object.values(components || {}))
    .filter(screen => typeof screen === 'function');
  await Promise.allSettled(pending.map(screen => screen()));
};

const fetchAddress = (router, address) => {
  const { matched } = router.resolve(address);
  return fetchScreens(matched);
};

// [[nome, endereço], …], da usada por último para a mais antiga
const usedScreens = () => {
  try {
    return JSON.parse(localStorage.getItem(USED_KEY)) || [];
  } catch {
    return [];
  }
};

const rememberScreen = ({ name, path }) => {
  if (!name) return;
  const others = usedScreens().filter(([used]) => used !== name);
  const latest = [[name, path], ...others].slice(0, REMEMBER);
  try {
    localStorage.setItem(USED_KEY, JSON.stringify(latest));
  } catch {
    // sem espaço ou navegação anônima: só perde a memória das telas
  }
};

// uma de cada vez, sem disputar com o que a pessoa está fazendo
const fetchUsualScreens = (router, [screen, ...rest] = usedScreens()) => {
  if (!screen) return;
  whenIdle(async () => {
    await fetchAddress(router, screen[1]);
    fetchUsualScreens(router, rest);
  });
};

// sem `pointer-events`, para o app não tomar a cor dela como a cor do topo da tela
const setupLoadingBar = router => {
  const bar = document.createElement('div');
  bar.className =
    'fixed inset-x-0 top-0 z-[60] h-[3px] origin-left bg-n-brand pointer-events-none';
  let timer = null;
  const hide = () => {
    clearTimeout(timer);
    bar.remove();
  };
  const show = () => {
    document.body.append(bar);
    bar.animate?.([{ transform: 'scaleX(0)' }, { transform: 'scaleX(0.9)' }], {
      duration: 6000,
      easing: 'cubic-bezier(0, 0.7, 0.2, 1)',
      fill: 'both',
    });
  };
  router.beforeEach(() => {
    hide();
    timer = setTimeout(show, BAR_AFTER);
  });
  router.afterEach(hide);
  router.onError(hide);
};

export const setupScreens = (router, i18n) => {
  const { pathname, search, hash } = window.location;
  fetchAddress(router, `${pathname}${search}${hash}`);

  router.afterEach((to, _from, failure) => {
    if (!failure) rememberScreen(to);
  });

  router.onError(async (error, to) => {
    if (!isMissingFile(error) || (await goToNewVersion(to.fullPath))) return;
    const isAnyOpen = router.currentRoute.value.matched.length > 0;
    if (isAnyOpen) useAlert(i18n.global.t('OUTSIDER_NAV.SCREEN_FAILED'));
    else window.outsiderNoSignal?.(); // views/outsider/_no_signal
  });
  setupLoadingBar(router);

  const onPoint = event => {
    const link = event.target.closest?.('a[href]');
    if (link?.origin === window.location.origin)
      fetchAddress(router, `${link.pathname}${link.search}`);
  };
  document.addEventListener('pointerover', onPoint, { passive: true });

  onQuiet(() => fetchUsualScreens(router));
};
