// OUTSIDER: as áreas do menu lateral do computador (o trilho de ícones) e o que cada uma mostra no painel ao lado.
//
// - Os nomes em "items" são os "name" dos itens do menuItems do Sidebar.vue (Chatwoot e módulos outsider), na ordem
//   em que aparecem no painel.
// - "main" é o módulo que dá nome e ícone à área. Sem ele, valem o "label" e o "icon" da área (ou os do módulo, quando a
//   pessoa só enxerga um).
// - Um módulo novo pode escolher a área sem mexer aqui: basta o item do menu ter navSection com a chave dela.
// - Item que não está em nenhuma lista (ex.: um módulo que o Chatwoot criar numa atualização) entra na área "Mais",
//   então nada some do menu.
export const NAV_AREAS = [
  {
    key: 'conversas',
    main: 'Conversation',
    label: 'OUTSIDER_NAV.AREAS.SERVICE',
    icon: 'i-lucide-message-circle',
    items: ['Conversation', 'Inbox', 'WhatsappStatus'],
  },
  {
    key: 'contatos',
    main: 'Contacts',
    label: 'OUTSIDER_NAV.AREAS.CONTACTS',
    icon: 'i-lucide-contact',
    items: ['Contacts', 'Companies'],
  },
  { key: 'crm', main: 'OutsiderCrm', items: ['OutsiderCrm'] },
  { key: 'erp', main: 'OutsiderErp', items: ['OutsiderErp'] },
  {
    key: 'telefonia',
    main: 'OutsiderVoice',
    items: ['OutsiderMyPhone', 'OutsiderVoice'],
  },
  {
    key: 'aplicativos',
    label: 'OUTSIDER_NAV.AREAS.APPS',
    icon: 'i-lucide-layout-grid',
    items: ['OutsiderMicrosoft', 'OutsiderGoogle'],
  },
  {
    key: 'gestao',
    label: 'OUTSIDER_NAV.AREAS.MANAGE',
    icon: 'i-lucide-chart-spline',
    items: ['Reports', 'Campaigns', 'Captain', 'Portals'],
  },
  {
    key: 'mais',
    label: 'OUTSIDER_NAV.AREAS.MORE',
    icon: 'i-lucide-ellipsis',
    items: [],
  },
];

// no pé do trilho, junto do perfil
export const NAV_BOTTOM_AREAS = [
  { key: 'novidades', main: 'OutsiderNovidades', items: ['OutsiderNovidades'] },
  {
    key: 'config',
    main: 'Settings',
    icon: 'i-lucide-settings',
    items: ['Settings'],
  },
];

// as Configurações, separadas por assunto (o que não está aqui aparece em "Mais")
const SETTINGS_BLOCKS = [
  {
    label: 'OUTSIDER_NAV.SETTINGS.COMPANY',
    items: [
      'Settings Account Settings',
      'Settings Outsider Appearance',
      'Settings Agents',
      'Settings Teams',
      'Settings Outsider Access',
      'Settings Custom Roles',
    ],
  },
  {
    label: 'OUTSIDER_NAV.SETTINGS.SERVICE',
    items: [
      'Settings Inboxes',
      'Settings Labels',
      'Settings Canned Responses',
      'Settings Custom Attributes',
      'Settings Agent Assignment',
      'Settings Sla',
      'Conversation Workflow',
    ],
  },
  {
    label: 'OUTSIDER_NAV.SETTINGS.AUTOMATION',
    items: [
      'Settings Automation',
      'Settings Macros',
      'Settings Agent Bots',
      'Settings Outsider Bots',
    ],
  },
  {
    label: 'OUTSIDER_NAV.SETTINGS.CONNECTIONS',
    items: [
      'Settings Integrations',
      'Settings Outsider Teams',
      'Settings Outsider Google',
      'Settings Outsider Push',
    ],
  },
];

const MORE = 'OUTSIDER_NAV.AREAS.MORE';
const ORGANIZE = 'OUTSIDER_NAV.ORGANIZE';
const CHANNELS = 'Channels';
// grupos que cada empresa enche do jeito dela: sempre num título que abre e fecha
const OWN_GROUPS = ['Folders', 'Teams', 'Labels', 'Segments', 'Tagged With'];
// grupo maior que isto também abre e fecha, para o painel não virar uma lista sem fim
const OPEN_LIMIT = 4;

// módulos -> [{ key, label, icon, modules, main, i18n }] (áreas vazias ficam de fora)
export const groupByArea = modules => {
  const all = [...NAV_AREAS, ...NAV_BOTTOM_AREAS];
  const areaOf = module =>
    all.find(area => area.items.includes(module.name)) ||
    all.find(area => area.key === module.navSection) ||
    all.find(area => area.key === 'mais');

  const build = area => {
    const mine = modules
      .filter(module => areaOf(module) === area)
      .sort((a, b) => {
        const ia = area.items.indexOf(a.name);
        const ib = area.items.indexOf(b.name);
        return (ia < 0 ? 99 : ia) - (ib < 0 ? 99 : ib);
      });
    if (!mine.length) return null;
    const main =
      mine.find(module => module.name === area.main) ||
      (mine.length === 1 || !area.label ? mine[0] : null);
    return {
      key: area.key,
      modules: mine,
      main,
      label: main ? main.label : area.label,
      // o nome da área é uma chave de tradução; o do módulo já vem traduzido
      i18n: !main,
      icon: (area.key === 'config' && area.icon) || main?.icon || area.icon,
      // um destino só (Novidades): o clique abre a tela, sem painel
      single: mine.length === 1 && !!mine[0].to,
    };
  };

  return {
    top: NAV_AREAS.map(build).filter(Boolean),
    bottom: NAV_BOTTOM_AREAS.map(build).filter(Boolean),
  };
};

const row = (item, module = null) => ({ item, module });

const settingsBlocks = module => {
  const items = module.groups.flatMap(group => group.items);
  const used = new Set();
  const blocks = SETTINGS_BLOCKS.map(({ label, items: names }) => {
    const mine = names
      .map(name => items.find(item => item.name === name))
      .filter(Boolean);
    mine.forEach(item => used.add(item));
    return {
      key: label,
      kind: 'list',
      label,
      i18n: true,
      rows: mine.map(item => row(item)),
    };
  });
  const rest = items.filter(item => !used.has(item));
  blocks.push({
    key: 'rest',
    kind: 'list',
    label: MORE,
    i18n: true,
    rows: rest.map(item => row(item)),
  });
  return blocks
    .filter(block => block.rows.length)
    .map(block => ({ ...block, module: module.name }));
};

// um módulo com opções -> blocos: as opções soltas, os Canais, os grupos pequenos (título fixo) e, no fim, os que
// abrem e fecham
const moduleBlocks = module => {
  const blocks = [];
  const own = [];
  const long = [];
  module.groups.forEach(group => {
    const base = { key: group.name, module: module.name };
    const fold = {
      name: group.name,
      label: group.label,
      icon: group.icon,
      items: group.items,
    };
    if (group.name === CHANNELS)
      blocks.push({ ...base, kind: 'channels', group });
    else if (OWN_GROUPS.includes(group.name)) own.push(fold);
    else if (group.label && group.items.length > OPEN_LIMIT) long.push(fold);
    else
      blocks.push({
        ...base,
        kind: 'list',
        label: group.label,
        group: group.label ? group.name : null,
        rows: group.items.map(item => row(item)),
      });
  });
  [
    [ORGANIZE, own],
    [MORE, long],
  ].forEach(([label, folds]) => {
    if (folds.length)
      blocks.push({
        key: `${module.name}-${label}`,
        kind: 'folds',
        module: module.name,
        // um grupo só não precisa do título "Mais" em cima
        label:
          blocks.length && !(label === MORE && folds.length < 2) ? label : '',
        i18n: true,
        folds,
      });
  });
  return blocks;
};

// o que o painel mostra de uma área: [{ key, kind: 'list' | 'channels' | 'folds', label, ... }]
export const panelBlocks = area => {
  const { main, modules } = area;
  if (main?.name === 'Settings') return settingsBlocks(main);

  // aplicativos: um bloco por empresa, com o nome dela e se a conta está conectada
  if (modules.some(module => module.layout === 'apps'))
    return modules.map(module => ({
      key: module.name,
      kind: 'list',
      module: module.name,
      label: module.label,
      status: module.appStatus,
      app: true,
      rows: (module.to
        ? [module]
        : module.groups.flatMap(group => group.items)
      ).map(item => row(item)),
    }));

  // área com vários módulos do mesmo peso (Gestão): cada um abre e fecha
  if (!main) {
    const singles = modules.filter(module => module.to);
    const folds = modules
      .filter(module => !module.to)
      .map(module => ({
        name: module.name,
        module: module.name,
        label: module.label,
        icon: module.icon,
        items: module.groups.flatMap(group => group.items),
      }));
    return [
      { key: 'folds', kind: 'folds', folds },
      {
        key: 'singles',
        kind: 'list',
        rows: singles.map(module => row(module, module.name)),
      },
    ].filter(block => (block.folds || block.rows).length);
  }

  // área de um módulo principal: os outros (um destino cada) entram na primeira lista dele
  const blocks = main.to
    ? [{ key: main.name, kind: 'list', rows: [row(main, main.name)] }]
    : moduleBlocks(main);
  const others = modules.filter(module => module !== main);
  if (others.length) {
    if (blocks[0]?.kind !== 'list' || blocks[0].label)
      blocks.unshift({ key: 'others', kind: 'list', rows: [] });
    const [first] = blocks;
    others.forEach(module => {
      if (!module.to) blocks.push(...moduleBlocks(module));
      // na ordem de "items": o que vem antes do principal (Meu telefone, do técnico) abre a lista
      else if (modules.indexOf(module) < modules.indexOf(main))
        first.rows.unshift(row(module, module.name));
      // a Caixa de Entrada fica logo abaixo de "Todas as conversas"
      else if (module.name === 'Inbox')
        first.rows.splice(1, 0, {
          ...row(module, module.name),
          // o Chatwoot usa o mesmo desenho em "Todas as conversas"
          icon: 'i-lucide-bell',
        });
      else first.rows.push(row(module, module.name));
    });
    if (!first.rows.length) blocks.shift();
  }
  return blocks;
};
