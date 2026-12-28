// OUTSIDER: no lugar de '@highlightjs/vue-plugin' (ver vite.outsider.ts). O código colorido só aparece em algumas telas de
// configuração (o trecho para colar no site, por exemplo): os 370 KB das cores vêm quando uma delas abre.
import { lazyPart } from '../parts';

const load = async () => {
  const [{ default: plugin }] = await Promise.all([
    import('@highlightjs/vue-plugin'),
    import('highlight.js/lib/common'),
  ]);
  return plugin.component;
};

export default {
  install: app => app.component('highlightjs', lazyPart(load)),
};
