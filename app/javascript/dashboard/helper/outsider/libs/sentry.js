// OUTSIDER: no lugar de '@sentry/vue' (ver vite.outsider.ts). O Chatwoot só avisa erros ao Sentry quando há um endereço
// configurado (window.errorLoggingConfig); sem ele, os 450 KB da biblioteca nem são baixados. Com ele, a biblioteca vem no
// init e o que acontecer antes de ela chegar espera na fila.
let library = null;

const later =
  name =>
  (...args) => {
    library?.then(sentry => sentry[name](...args));
  };

export const captureException = later('captureException');
export const setContext = later('setContext');

export const browserTracingIntegration = options => sentry =>
  sentry.browserTracingIntegration(options);

export const init = ({ integrations = [], ...options }) => {
  library = import('@sentry/vue');
  library.then(sentry =>
    sentry.init({
      ...options,
      integrations: integrations.map(integration => integration(sentry)),
    })
  );
};
