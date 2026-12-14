// OUTSIDER (Contatos): "Prima Foods SA" -> "PF" (avatar de empresa e de pessoa sem foto)
export const initials = name =>
  String(name || '')
    .replace(/[^\p{L}\p{N}\s]/gu, ' ')
    .split(/\s+/)
    .filter(word => word.length > 1 || /\d/.test(word))
    .slice(0, 2)
    .map(word => word[0].toUpperCase())
    .join('') || '?';
