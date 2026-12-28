// OUTSIDER (Teams com jeito de WhatsApp): as cores do Teams no celular. Cada equipe tem a sua (bloco, borda e canais), e
// nos grupos cada pessoa tem a cor do nome. A mesma equipe ou pessoa tem sempre a mesma cor.
const TEAM_COLORS = [
  { soft: '#e2f4e5', line: '#a9d9b4', strong: '#00663b' },
  { soft: '#e3ecfd', line: '#a9c3f3', strong: '#1d4ed8' },
  { soft: '#fdeedd', line: '#f2c999', strong: '#b45309' },
  { soft: '#f1e8fd', line: '#cfb4f5', strong: '#6d28d9' },
  { soft: '#dff4f6', line: '#a3d8de', strong: '#0b7285' },
  { soft: '#fde7ef', line: '#f3b3cb', strong: '#be185d' },
  { soft: '#f3f0da', line: '#d9d09a', strong: '#6b5d00' },
  { soft: '#fde8e6', line: '#f3b5af', strong: '#b42318' },
];

const NAME_COLORS = [
  '#7c3aed',
  '#0b7285',
  '#c2410c',
  '#1d4ed8',
  '#be185d',
  '#15803d',
  '#a16207',
  '#b91c1c',
];

const hash = text =>
  [...String(text || '')].reduce(
    (total, letter) => (total * 31 + letter.codePointAt(0)) % 100003,
    7
  );

// as equipes da lista, em ordem alfabética: as primeiras oito nunca repetem a cor da vizinha
export const teamColors = names =>
  Object.fromEntries(
    [...names]
      .sort((a, b) => a.localeCompare(b))
      .map((name, index) => [name, TEAM_COLORS[index % TEAM_COLORS.length]])
  );

export const teamStyle = color => ({
  '--team-soft': color.soft,
  '--team-line': color.line,
  '--team-strong': color.strong,
});

export const nameColor = id => NAME_COLORS[hash(id) % NAME_COLORS.length];

// numa conversa, duas pessoas só repetem a cor quando já não há cor livre
export const nameColorsInChat = () => {
  const taken = new Map();
  return name => {
    if (!taken.has(name)) {
      const start = hash(name) % NAME_COLORS.length;
      const inUse = new Set(taken.values());
      const free = NAME_COLORS.map(
        (_, step) => NAME_COLORS[(start + step) % NAME_COLORS.length]
      ).find(color => !inUse.has(color));
      taken.set(name, free || NAME_COLORS[start]);
    }
    return taken.get(name);
  };
};

// "Técnicos de campo" -> "TC"
export const initials = name => {
  const words = String(name || '')
    .split(/[\s·/-]+/)
    .filter(word => word.length > 2 || /^[A-Z0-9]/.test(word));
  const letters = words.length > 1 ? words[0][0] + words[1][0] : words[0];
  return String(letters || '#')
    .slice(0, 2)
    .toUpperCase();
};
