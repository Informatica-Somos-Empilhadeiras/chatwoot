// OUTSIDER (app Somos Chat): Favoritos do telefone. Ficam no servidor, por pessoa (Outsider::PhoneFavorite): antes ficavam
// só no aparelho e sumiam. O aparelho guarda uma cópia para a lista aparecer na hora ao abrir. A estrela de Ramais,
// Recentes, Contatos e Teclado marca e desmarca. Os que já estavam no aparelho sobem uma vez, na primeira abertura.
import { reactive } from 'vue';
import PhoneFavoritesAPI from 'dashboard/api/outsider/phoneFavorites';

const OLD_KEY = 'outsider_phone_favorites';
const COPY_KEY = 'outsider_phone_favorites_copy';

export const favoritesState = reactive({ list: [], loaded: false });

const read = key => {
  try {
    const list = JSON.parse(localStorage.getItem(key) || '[]');
    return Array.isArray(list) ? list : [];
  } catch {
    return [];
  }
};

const write = (key, list) => {
  try {
    if (list) localStorage.setItem(key, JSON.stringify(list));
    else localStorage.removeItem(key);
  } catch {
    // sem localStorage a lista vem só do servidor
  }
};

favoritesState.list = read(COPY_KEY);

const digits = value => String(value || '').replace(/[^\d*#]/g, '');
// o mesmo número com ou sem 55/DDD conta como um só (comparando o fim)
const same = (a, b) => {
  const x = digits(a);
  const y = digits(b);
  if (!x || !y) return false;
  if (x.length <= 4 || y.length <= 4) return x === y;
  return x.slice(-10) === y.slice(-10);
};

const keep = list => {
  favoritesState.list = list || [];
  write(COPY_KEY, favoritesState.list);
};

let loading = null;
export const loadFavorites = ({ force = false } = {}) => {
  if (loading) return loading;
  if (favoritesState.loaded && !force) return Promise.resolve();
  const old = read(OLD_KEY);
  loading = (
    old.length ? PhoneFavoritesAPI.addMany(old) : PhoneFavoritesAPI.list()
  )
    .then(({ data }) => {
      keep(data.favorites);
      favoritesState.loaded = true;
      if (old.length) write(OLD_KEY, null);
    })
    .catch(() => {
      // sem resposta: fica a cópia do aparelho
    })
    .finally(() => {
      loading = null;
    });
  return loading;
};

export const isFavorite = number =>
  favoritesState.list.some(item => same(item.number, number));

// muda na hora e confirma com o servidor; sem resposta, volta como estava e devolve false
export const toggleFavorite = async ({ number, name, thumbnail }) => {
  if (!digits(number)) return true;
  const before = favoritesState.list;
  const removing = isFavorite(number);
  favoritesState.list = removing
    ? before.filter(item => !same(item.number, number))
    : [
        ...before,
        {
          number: digits(number),
          name: name || '',
          thumbnail: thumbnail || '',
        },
      ];
  try {
    const { data } = removing
      ? await PhoneFavoritesAPI.remove(number)
      : await PhoneFavoritesAPI.add(number, name);
    keep(data.favorites);
    return true;
  } catch {
    favoritesState.list = before;
    return false;
  }
};
