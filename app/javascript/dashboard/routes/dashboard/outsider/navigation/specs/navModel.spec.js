import { toModules, moduleCount, itemsOf } from '../navModel';
import { groupByArea, panelBlocks } from '../areas';
import { shortCount } from '../desktop/navCounts';

const allowed = () => true;
const menu = [
  {
    name: 'Conversation',
    label: 'Conversas',
    children: [
      { name: 'All', label: 'Todas', to: '/all', badgeCount: 12 },
      { name: 'Mentions', label: 'Menções', to: '/mentions', badgeCount: 2 },
      {
        name: 'Channels',
        label: 'Canais',
        children: [
          { name: 'wa-1', label: 'WhatsApp', to: '/inbox/1', badgeCount: 6 },
        ],
      },
    ],
  },
  { name: 'NovoModulo', label: 'Novo', to: '/novo' },
  { name: 'Reports', label: 'Relatórios', to: '/reports' },
];

describe('navModel', () => {
  it('turns the menu into modules with loose items first and titled groups', () => {
    const [conversation] = toModules(menu, allowed);
    expect(conversation.groups.map(g => g.name)).toEqual([
      'Conversation-main',
      'Channels',
    ]);
    expect(itemsOf(conversation)).toHaveLength(3);
  });

  it('uses the biggest count of the module, since the options overlap', () => {
    const [conversation] = toModules(menu, allowed);
    expect(moduleCount(conversation, {})).toBe(12);
  });

  it('puts every module in one area and unknown ones in "Mais"', () => {
    const { top } = groupByArea(toModules(menu, allowed));
    expect(top.map(area => area.key)).toEqual(['conversas', 'gestao', 'mais']);
    expect(top[2].modules[0].name).toBe('NovoModulo');
  });
});

describe('panelBlocks', () => {
  const leaf = name => ({ name, label: name, to: `/${name}` });
  const leaves = count =>
    Array.from({ length: count }, (_, index) => leaf(`item-${index}`));
  const areasOf = items => {
    const { top, bottom } = groupByArea(toModules(items, allowed));
    return [...top, ...bottom];
  };
  const itemsIn = blocks =>
    blocks.flatMap(block => {
      if (block.kind === 'channels') return block.group.items;
      if (block.kind === 'folds') return block.folds.flatMap(f => f.items);
      return block.rows.map(row => row.item);
    });

  it('mixes the inbox and the status page with the conversations', () => {
    const [area] = areasOf([
      { ...leaf('Inbox') },
      {
        name: 'Conversation',
        label: 'Conversas',
        children: [
          leaf('All'),
          leaf('Mentions'),
          { name: 'Channels', label: 'Canais', children: leaves(3) },
          { name: 'Labels', label: 'Etiquetas', children: leaves(2) },
        ],
      },
      { ...leaf('WhatsappStatus') },
    ]);
    const blocks = panelBlocks(area);
    expect(blocks.map(block => block.kind)).toEqual([
      'list',
      'channels',
      'folds',
    ]);
    expect(blocks[0].rows.map(row => row.item.name)).toEqual([
      'All',
      'Inbox',
      'Mentions',
      'WhatsappStatus',
    ]);
  });

  it('keeps small groups open and folds the long ones', () => {
    const [area] = areasOf([
      {
        name: 'OutsiderErp',
        label: 'ERP',
        navSection: 'vendas',
        children: [
          { name: 'long', label: 'Relatórios', children: leaves(5) },
          { name: 'small', label: 'Orçamentos e OS', children: leaves(3) },
        ],
      },
    ]);
    const [small, long] = panelBlocks(area);
    expect(area.key).toBe('erp');
    expect(small).toMatchObject({ kind: 'list', label: 'Orçamentos e OS' });
    expect(long.folds[0].name).toBe('long');
  });

  it('shows every option of every area, whatever the menu has', () => {
    const items = [
      {
        name: 'Settings',
        label: 'Configurações',
        children: [leaf('Settings Agents'), leaf('Settings Nova')],
      },
      { name: 'Reports', label: 'Relatórios', children: leaves(6) },
      { name: 'Portals', label: 'Ajuda', children: leaves(2) },
      { name: 'NovoModulo', label: 'Novo', children: leaves(9) },
      {
        name: 'OutsiderGoogle',
        label: 'Google',
        layout: 'apps',
        children: leaves(3),
      },
      { ...leaf('OutsiderMyPhone') },
      { name: 'OutsiderVoice', label: 'Telefonia', children: leaves(3) },
      { ...leaf('OutsiderNovidades') },
    ];
    const modules = toModules(items, allowed);
    const shown = areasOf(items).flatMap(area => itemsIn(panelBlocks(area)));
    expect(shown).toHaveLength(modules.flatMap(itemsOf).length);
  });
});

describe('navCounts', () => {
  it('caps long counts', () => {
    expect(shortCount(7)).toBe('7');
    expect(shortCount(150)).toBe('99+');
  });
});
