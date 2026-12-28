// OUTSIDER: o que o módulo outsider muda no empacotamento, para o app abrir mais leve (ver vite.config.ts).
import { resolve } from 'node:path';
import type { Plugin } from 'vite';

const DASHBOARD = resolve(__dirname, 'app/javascript/dashboard');

const ROUTE_FILES =
  /\/app\/javascript\/dashboard\/(routes|modules)\/.*(\.routes|\/routes|\/windowRoutes)\.js$/;
const SCREEN_IMPORT = /^import (\w+) from (['"][^'"]+\.vue['"]);?$/gm;
// a moldura do painel e a tela de conversas são o que quase todos abrem primeiro: vão no arquivo principal
const ALWAYS_NEEDED = ['AppContainer', 'ConversationView'];

const count = (code: string, pattern: RegExp) =>
  (code.match(pattern) || []).length;

// Os arquivos de rotas do Chatwoot importam todas as telas de uma vez, e o navegador baixava o painel inteiro
// (relatórios, configurações, CRM, ERP…) para mostrar uma conversa. Aqui cada tela vira um arquivo à parte, buscado
// quando a pessoa entra nela: "import Tela from './Tela.vue'" passa a "const Tela = () => import('./Tela.vue')", que o
// vue-router já entende (e `insist` pede de novo se o sinal falhar). Os arquivos de rotas ficam como estão, então uma
// atualização do Chatwoot não conflita. Só muda a tela usada apenas como `component:` da rota; qualquer outro uso deixa o
// import como era.
export const lazyScreens = (): Plugin => ({
  name: 'outsider-lazy-screens',
  enforce: 'pre',
  transform(code, id) {
    if (!ROUTE_FILES.test(id.split('?')[0])) return null;

    const body = code.replace(/^import .*$/gm, '');
    const lazy = code.replace(SCREEN_IMPORT, (line, name, path) => {
      const mentions = count(body, new RegExp(`\\b${name}\\b`, 'g'));
      const asRoute = count(body, new RegExp(`\\bcomponent: ${name}\\b`, 'g'));
      const onlyAsRoute = asRoute > 0 && mentions === asRoute;
      return onlyAsRoute && !ALWAYS_NEEDED.includes(name)
        ? `const ${name} = () => insist(() => import(${path}));`
        : line;
    });
    if (lazy === code) return null;
    const helper = `import { insist } from '${DASHBOARD}/helper/outsider/files.js';`;
    return { code: `${helper}\n${lazy}`, map: null };
  },
});

// Peças do Chatwoot que não fazem parte da primeira tela: [quem usa, a peça, quando buscar (ver helper/outsider/parts.js),
// o espaço que ela ocupa enquanto não chega]. Quem usa continua com o `import` normal, sem mexer no arquivo.
const PARTS = [
  [
    'conversation/ConversationView.vue',
    'conversation/ConversationBox.vue',
    'chat',
    'flex-1 min-w-0 bg-n-surface-1',
  ],
  [
    'conversation/ConversationView.vue',
    'conversation/ConversationSidebar.vue',
    'chat',
    'hidden md:block md:w-[320px] 2xl:w-[360px] shrink-0 bg-n-surface-2',
  ],
  [
    'conversation/ConversationView.vue',
    'commands/CmdBarConversationSnooze.vue',
    'chat',
  ],
  ['conversation/ReplyBox.vue', 'outsider/VoiceRecorder.vue', 'quiet'],
  [
    'dashboard/components/ChatList.vue',
    'filter/ConversationFilter.vue',
    'quiet',
  ],
  [
    'dashboard/components/ChatList.vue',
    'outsider/QuickSearchResults.vue',
    'quiet',
  ],
  [
    'dashboard/components/ChatList.vue',
    'conversationBulkActions/Index.vue',
    'quiet',
  ],
  [
    'dashboard/components/ChatList.vue',
    'ConversationWorkflow/ConversationResolveAttributesModal.vue',
    'quiet',
  ],
  [
    'NewConversation/ComposeConversation.vue',
    'components/ComposeNewConversationForm.vue',
    'quiet',
  ],
  ['dashboard/Dashboard.vue', 'copilot/CopilotContainer.vue', 'use'],
  ['dashboard/App.vue', 'app/UpdateBanner.vue', 'use'],
  ['dashboard/App.vue', 'app/StatusBanner.vue', 'use'],
  ['dashboard/components/index.js', './Code.vue', 'use'],
  ['dashboard/components/index.js', 'widgets/ColorPicker.vue', 'use'],
  ['dashboard/components/index.js', 'forms/PhoneInput.vue', 'use'],
  ['dashboard/components/index.js', 'DatePicker/DatePicker.vue', 'use'],
];
const PART = '\0outsider-part:';
const usedParts = new Set<number>();

export const lazyParts = (): Plugin => ({
  name: 'outsider-lazy-parts',
  enforce: 'pre',
  async resolveId(source, importer, options) {
    if (options.scan) return null; // procura de dependências (earlyDependencies): segue a peça de verdade
    const rule = PARTS.findIndex(
      ([user, part]) =>
        importer?.split('?')[0].endsWith(user) && source.endsWith(part)
    );
    if (rule < 0) return null;
    const part = await this.resolve(source, importer, {
      ...options,
      skipSelf: true,
    });
    if (part) usedParts.add(rule);
    return part && `${PART}${rule}:${part.id}.js`;
  },
  buildEnd() {
    PARTS.filter((_, rule) => !usedParts.has(rule)).forEach(([user, part]) =>
      this.warn(`${user} não importa mais ${part}: rever PARTS`)
    );
  },
  load(id) {
    if (!id.startsWith(PART)) return null;
    const [, rule, path] = id.match(/:(\d+):(.+)\.js$/) || [];
    const [, , when, space] = PARTS[Number(rule)];
    return `import { lazyPart } from '${DASHBOARD}/helper/outsider/parts.js';
export default lazyPart(() => import('${path}'), ${JSON.stringify({ when, space })});`;
  },
});

// Bibliotecas grandes que o painel importa sempre e quase nunca usa: no lugar delas entra um arquivo pequeno do módulo
// outsider, com as mesmas funções, que busca a verdadeira na hora do uso. O widget do site e as outras páginas não mudam.
const PANEL_FILE =
  /\/app\/javascript\/(dashboard|v3|entrypoints\/(dashboard|v3app)\.js)/;
const LIGHT_FILES = `${DASHBOARD}/helper/outsider/libs/`;
const LIGHT_LIBRARIES: Record<string, string> = {
  '@sentry/vue': 'sentry.js',
  '@amplitude/analytics-browser': 'amplitude.js',
  '@highlightjs/vue-plugin': 'highlight.js',
  '@formkit/vue': 'formkit.js',
  '@vueuse/core': 'vueuse.js',
};

export const lightLibraries = (): Plugin => ({
  name: 'outsider-light-libraries',
  enforce: 'pre',
  resolveId(source, importer, { scan }) {
    const file = LIGHT_LIBRARIES[source];
    if (!file || scan || !PANEL_FILE.test(importer || '')) return null;
    // dentro da versão leve, o nome é o da biblioteca verdadeira
    return importer?.startsWith(LIGHT_FILES) ? null : LIGHT_FILES + file;
  },
});

// Cada ícone do painel é um desenho dentro do CSS, e o preparo do CSS escrevia o mesmo desenho três vezes (duas para
// navegadores sem variáveis de CSS, que o painel não atende). Fica um só: o CSS cai pela metade.
const REPEATED_DRAWING =
  /(?:-webkit-)?mask-image:\s*url\("data:[^"]*"\);\s*(?=(?:-webkit-)?mask-image:\s*var\(--svg\))/g;

export const lightIcons = (): Plugin => ({
  name: 'outsider-light-icons',
  transform(code, id) {
    if (!/\.s?css(\?|$)|type=style/.test(id)) return null;
    const light = code.replace(REPEATED_DRAWING, '');
    return light === code ? null : { code: light, map: null };
  },
});

// O arquivo minúsculo vai junto com o vizinho que é buscado nas mesmas horas: menos pedidos ao servidor, sem engordar o começo
export const fewerFiles = (): Plugin => ({
  name: 'outsider-fewer-files',
  config: () => ({
    build: {
      rollupOptions: { output: { experimentalMinChunkSize: 3000 } },
    },
  }),
});

// Só no `bin/vite dev`: com as telas vindo uma a uma, o Vite descobria as bibliotecas delas aos poucos e recarregava a página
// a cada descoberta. Aqui ele procura todas de uma vez, quando liga.
export const earlyDependencies = (): Plugin => ({
  name: 'outsider-early-dependencies',
  apply: 'serve',
  config: () => ({
    optimizeDeps: {
      entries: ['entrypoints/dashboard.js', 'entrypoints/v3app.js'],
    },
  }),
});
