/* global axios */
// OUTSIDER (app Somos Chat): favoritos do telefone, guardados no servidor por pessoa (Outsider::PhoneFavorite)
import ApiClient from '../ApiClient';

class PhoneFavoritesAPI extends ApiClient {
  constructor() {
    super('outsider/phone_favorites', { accountScoped: true });
  }

  list() {
    return axios.get(this.url);
  }

  add(number, name) {
    return axios.post(this.url, { number, name });
  }

  // vários de uma vez: os que estavam só no aparelho antes desta versão
  addMany(items) {
    return axios.post(this.url, { items });
  }

  remove(number) {
    return axios.delete(`${this.url}/remove`, { params: { number } });
  }
}

export default new PhoneFavoritesAPI();
