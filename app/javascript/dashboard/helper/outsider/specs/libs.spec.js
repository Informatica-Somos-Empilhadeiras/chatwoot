import { readFileSync, readdirSync } from 'node:fs';
import { join, resolve } from 'node:path';

import * as sentry from '../libs/sentry';
import * as amplitude from '../libs/amplitude';

const JAVASCRIPT = resolve(__dirname, '../../../..');
const PANEL = [
  'dashboard',
  'v3',
  'entrypoints/dashboard.js',
  'entrypoints/v3app.js',
];
const IGNORED = /node_modules|spec|\/libs\//;

const codeOf = path => {
  const full = join(JAVASCRIPT, path);
  if (IGNORED.test(full)) return [];
  if (/\.(js|vue)$/.test(path)) return [readFileSync(full, 'utf8')];
  if (/\.\w+$/.test(path)) return [];
  return readdirSync(full).flatMap(name => codeOf(join(path, name)));
};

// o Chatwoot pode passar a usar outra função da biblioteca numa atualização: este teste avisa que falta no arquivo leve
const usedNames = (library, alias) => [
  ...new Set(
    PANEL.flatMap(codeOf)
      .filter(code => code.includes(`from '${library}'`))
      .flatMap(code => [
        ...code.matchAll(new RegExp(`\\b${alias}\\.(\\w+)`, 'g')),
      ])
      .map(([, name]) => name)
  ),
];

describe('bibliotecas leves', () => {
  it('têm todas as funções do Sentry que o painel usa', () => {
    const names = usedNames('@sentry/vue', 'Sentry');
    expect(names).toContain('captureException');
    names.forEach(name => expect(sentry).toHaveProperty(name));
  });

  it('têm todas as funções do Amplitude que o painel usa', () => {
    const names = [
      ...usedNames('@amplitude/analytics-browser', 'amplitude'),
      ...usedNames('@amplitude/analytics-browser', 'analytics'),
    ];
    expect(names).toContain('init');
    names.forEach(name => expect(amplitude).toHaveProperty(name));
  });

  it('não fazem nada sem a configuração', () => {
    expect(() => sentry.captureException(new Error('teste'))).not.toThrow();
    expect(() => amplitude.track('teste')).not.toThrow();
  });
});
