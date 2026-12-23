// OUTSIDER (app Somos Chat): Favoritos do telefone. Ficam neste aparelho (localStorage), por conta: número e nome,
// na ordem em que foram marcados. A estrela do Teclado, dos Recentes e dos Contatos marca e desmarca.
import { reactive } from 'vue';

const KEY = 'outsider_phone_favorites';

export const favoritesState = reactive({ list: [] });

try {
  favoritesState.list = JSON.parse(localStorage.getItem(KEY) || '[]');
} catch {
  favoritesState.list = [];
}

const digits = value => String(value || '').replace(/[^\d*#]/g, '');
// o mesmo número com ou sem 55/DDD conta como um só (comparando o fim)
const same = (a, b) => {
  const x = digits(a);
  const y = digits(b);
  if (!x || !y) return false;
  if (x.length <= 4 || y.length <= 4) return x === y;
  return x.slice(-10) === y.slice(-10);
};

const save = () => {
  try {
    localStorage.setItem(KEY, JSON.stringify(favoritesState.list));
  } catch {
    // sem localStorage os favoritos ficam só nesta tela
  }
};

export const isFavorite = number =>
  favoritesState.list.some(item => same(item.number, number));

export const toggleFavorite = ({ number, name, thumbnail }) => {
  if (!digits(number)) return;
  if (isFavorite(number)) {
    favoritesState.list = favoritesState.list.filter(
      item => !same(item.number, number)
    );
  } else {
    favoritesState.list = [
      ...favoritesState.list,
      { number: digits(number), name: name || '', thumbnail: thumbnail || '' },
    ];
  }
  save();
};
