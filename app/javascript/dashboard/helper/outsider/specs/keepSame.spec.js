import { computed, ref, h } from 'vue';
import { keepSame } from '../keepSame';

const menu = unread => [
  { name: 'Conversas', to: { name: 'home' }, badgeCount: unread },
  { name: 'Contatos', to: { name: 'contacts' }, activeOn: ['a', 'b'] },
];

describe('keepSame', () => {
  it('devolve o mesmo objeto quando nada mudou', () => {
    const before = menu(1);
    expect(keepSame(before, menu(1))).toBe(before);
  });

  it('troca só o item que mudou', () => {
    const before = menu(1);
    const after = keepSame(before, menu(2));
    expect(after).toEqual(menu(2));
    expect(after[0]).not.toBe(before[0]);
    expect(after[0].to).toBe(before[0].to);
    expect(after[1]).toBe(before[1]);
  });

  it('percebe item que entrou, saiu ou mudou de lugar', () => {
    const before = menu(1);
    expect(keepSame(before, before.slice(0, 1))).toEqual(before.slice(0, 1));
    expect(keepSame(before.slice(0, 1), before)).toEqual(before);
    const swapped = [before[1], before[0]];
    expect(keepSame(before, swapped)).toEqual(swapped);
  });

  it('percebe campo que entrou ou saiu, mesmo vazio', () => {
    const before = { name: 'x', icon: undefined };
    expect(keepSame(before, { name: 'x' })).not.toBe(before);
    expect(keepSame({ name: 'x' }, before)).toHaveProperty('icon');
  });

  it('não junta funções nem elementos da tela', () => {
    const before = { open: () => 1, icon: h('i') };
    const after = { open: () => 2, icon: h('b') };
    const merged = keepSame(before, after);
    expect(merged.open).toBe(after.open);
    expect(merged.icon).toBe(after.icon);
  });

  it('num computed, quem usa só é avisado quando muda', () => {
    const unread = ref(1);
    const items = computed(before => keepSame(before, menu(unread.value % 2)));
    const draw = vi.fn(() => items.value.length);
    const view = computed(draw);
    expect(view.value).toBe(2);
    unread.value = 3;
    expect(view.value).toBe(2);
    expect(draw).toHaveBeenCalledTimes(1);
    unread.value = 4;
    expect(view.value).toBe(2);
    expect(draw).toHaveBeenCalledTimes(2);
  });
});
