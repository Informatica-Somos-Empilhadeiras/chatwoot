// OUTSIDER: o menu é montado de novo, com objetos novos, a cada número ou permissão que chega do servidor, e o Vue redesenhava
// o menu inteiro (na abertura do painel, umas dez vezes) mesmo quando nada tinha mudado. Aqui o que ficou igual continua sendo o
// mesmo objeto, e só o item que mudou é redesenhado. Uso: computed(before => keepSame(before, novoValor()))
import { isVNode } from 'vue';

const isPlain = value =>
  !!value &&
  Object.getPrototypeOf(value) === Object.prototype &&
  !isVNode(value);

const sameKeys = (before, after) =>
  Object.keys(before).length === Object.keys(after).length;

export const keepSame = (before, after) => {
  if (Object.is(before, after)) return before;

  const lists = Array.isArray(before) && Array.isArray(after);
  if (!lists && !(isPlain(before) && isPlain(after))) return after;

  const merged = lists ? [] : {};
  let isSame = sameKeys(before, after);
  Object.keys(after).forEach(key => {
    merged[key] = keepSame(before[key], after[key]);
    if (merged[key] !== before[key] || !(key in before)) isSame = false;
  });
  return isSame ? before : merged;
};
