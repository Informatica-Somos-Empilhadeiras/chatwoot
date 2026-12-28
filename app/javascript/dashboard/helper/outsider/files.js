// OUTSIDER: o painel é dividido em arquivos, buscados conforme o uso (ver vite.outsider.ts). Um deles pode não vir por dois
// motivos, com saídas diferentes:
//  - o sinal falhou: pede de novo (`insist` por pouco tempo, `tryLater` até o sinal voltar);
//  - saiu uma versão nova com o painel aberto e o arquivo antigo não existe mais: a página recarrega (`goToNewVersion`).
const WAITS = [400, 1200];
const FIRST_WAIT = 700;
const LONGEST_WAIT = 30000;
const RELOAD_KEY = 'outsider:recarga';
const RELOAD_GAP = 30000;
const PANEL_FILE = /^https?:\/\/[^/]+\/vite/;

export const isMissingFile = error =>
  /dynamically imported module|importing a module script failed|unable to preload/i.test(
    String(error?.message)
  );

// o Vite não pede de novo o CSS que falhou, e a tela apareceria sem estilo. Só vale o CSS do painel: o de fora (uma extensão
// do navegador, por exemplo) pode estar bloqueado para sempre
const failedStyles = new Set();
document.addEventListener(
  'error',
  ({ target }) => {
    if (target.rel === 'stylesheet' && PANEL_FILE.test(target.href))
      failedStyles.add(target);
  },
  true
);

const fetchStyle = link =>
  new Promise((resolve, reject) => {
    const again = link.cloneNode();
    again.addEventListener('load', resolve);
    again.addEventListener('error', () =>
      reject(new Error(`Unable to preload CSS for ${link.href}`))
    );
    failedStyles.delete(link);
    link.replaceWith(again);
  });

export const insist = async (load, [wait, ...waits] = WAITS) => {
  try {
    if (failedStyles.size) await Promise.all([...failedStyles].map(fetchStyle));
    return await load();
  } catch (error) {
    if (!wait || !isMissingFile(error)) throw error;
    await new Promise(resolve => {
      setTimeout(resolve, wait);
    });
    return insist(load, waits);
  }
};

// quando a internet volta ou de tempo em tempo, cada vez mais espaçado
export const tryLater = (callback, attempts) => {
  let timer = null;
  const next = () => {
    clearTimeout(timer);
    window.removeEventListener('online', next);
    callback();
  };
  timer = setTimeout(next, Math.min(FIRST_WAIT * attempts ** 2, LONGEST_WAIT));
  window.addEventListener('online', next);
};

const hasReloadedNow = () => {
  try {
    const last = Number(sessionStorage.getItem(RELOAD_KEY)) || 0;
    return Date.now() - last < RELOAD_GAP;
  } catch {
    return true; // sem como lembrar, não arrisca recarregar sem parar
  }
};

// a página que o servidor entrega agora usa um arquivo que esta aqui não conhece?
const hasNewVersion = async () => {
  try {
    const page = await fetch(window.location.href, { cache: 'no-store' });
    const [file] =
      (await page.text()).match(/\/vite\/assets\/[\w.-]+\.js/) || [];
    return (
      !!file && !document.querySelector(`[src$="${file}"], [href$="${file}"]`)
    );
  } catch {
    return false; // sem internet
  }
};

// Responde se vai recarregar. Uma vez só: se não resolver, não fica em volta disso
export const goToNewVersion = async address => {
  if (hasReloadedNow() || !(await hasNewVersion())) return false;
  sessionStorage.setItem(RELOAD_KEY, Date.now());
  window.location.assign(address);
  return true;
};
