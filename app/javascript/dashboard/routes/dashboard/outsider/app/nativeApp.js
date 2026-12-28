// OUTSIDER (app Android Somos Chat): o Chatwoot aberto dentro do app (WebView). O app põe "SomosChatApp" no
// User-Agent, a classe somos-app no <html> e a ponte window.SomosApp (permissões, áudio da ligação...).
// O botão Voltar do celular chama window.__somosBack(): se uma tela daqui estiver aberta (menu Mais, opções,
// anexos), ela fecha e o app não volta a página.
export const isNativeApp = () =>
  typeof window !== 'undefined' &&
  (!!window.SomosApp || /SomosChatApp\//.test(navigator.userAgent || ''));

export const openAppPermissions = () => {
  try {
    window.SomosApp?.openPermissions?.();
  } catch {
    // app antigo sem a tela de permissões
  }
};

// fotos subindo para o Chatwoot: com o aviso "Enviando fotos", o Android deixa terminar com a tela bloqueada (app 1.4);
// sent de total já chegaram, e 0 de 0 quando não há mais nada subindo
export const reportUpload = (sent, total) => {
  try {
    window.SomosApp?.uploading?.(sent, total);
  } catch {
    // app antigo: o envio segue com o app aberto
  }
};

// pilha de "voltar": a última tela aberta fecha primeiro; devolve como tirar da pilha
const backStack = [];

export const onAppBack = handler => {
  backStack.push(handler);
  return () => {
    const index = backStack.lastIndexOf(handler);
    if (index >= 0) backStack.splice(index, 1);
  };
};

if (typeof window !== 'undefined') {
  // eslint-disable-next-line no-underscore-dangle
  window.__somosBack = () => {
    const handler = backStack[backStack.length - 1];
    if (!handler) return false;
    handler();
    return true;
  };
}

// Barras do celular (hora/bateria em cima, navegação embaixo) com a cor da tela que está por baixo delas, como no
// WhatsApp: verde no chat e no telefone, branco na lista. O app pinta as barras com SomosApp.setBars(cima, baixo).
const COLOR = /rgba?\(([\d.]+),\s*([\d.]+),\s*([\d.]+)(?:,\s*([\d.]+))?\)/g;

const colorsOf = style => {
  const found = [];
  const add = text => {
    [...(text || '').matchAll(COLOR)].forEach(m => {
      const alpha = m[4] === undefined ? 1 : Number(m[4]);
      if (alpha >= 0.6) found.push(`rgb(${m[1]}, ${m[2]}, ${m[3]})`);
    });
  };
  add(style.backgroundImage);
  add(style.backgroundColor);
  return found;
};

const colorAt = (y, last) => {
  const stack = document.elementsFromPoint(window.innerWidth / 2, y);
  const hit = stack.find(el => colorsOf(getComputedStyle(el)).length);
  if (!hit) return getComputedStyle(document.body).backgroundColor || '#ffffff';
  const found = colorsOf(getComputedStyle(hit));
  return last ? found[found.length - 1] : found[0];
};

let lastBars = '';
const syncBars = () => {
  if (document.hidden) return;
  try {
    const top = colorAt(1, false);
    const bottom = colorAt(window.innerHeight - 2, true);
    const key = `${top}|${bottom}`;
    if (key === lastBars) return;
    lastBars = key;
    window.SomosApp.setBars(top, bottom);
  } catch {
    // app antigo sem setBars
  }
};

if (typeof window !== 'undefined' && window.SomosApp?.setBars) {
  setInterval(syncBars, 600);
  document.addEventListener('visibilitychange', () => {
    lastBars = '';
    syncBars();
  });
}
