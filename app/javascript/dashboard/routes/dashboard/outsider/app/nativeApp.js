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
