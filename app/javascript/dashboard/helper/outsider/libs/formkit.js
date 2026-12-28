// OUTSIDER: no lugar de '@formkit/vue' no painel (ver vite.outsider.ts). Só a janela de conectar uma integração usa esses
// formulários: a biblioteca (200 KB) vem quando ela abre, já com a configuração que o Chatwoot passa ao iniciar.
import { lazyPart } from '../parts';

let panel = null;
let settings = null;

export const defaultConfig = options => options;

export const plugin = {
  install: (app, options) => {
    panel = app;
    settings = options;
  },
};

export const FormKit = lazyPart(async () => {
  const formkit = await import('@formkit/vue');
  panel.use(formkit.plugin, formkit.defaultConfig(settings));
  return formkit.FormKit;
});
