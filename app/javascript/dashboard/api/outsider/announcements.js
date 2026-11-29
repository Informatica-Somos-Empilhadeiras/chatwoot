/* global axios */
// OUTSIDER: Novidades (anúncios para a equipe e passo a passo com foco)
// (ver app/controllers/api/v1/accounts/outsider/announcements_controller.rb)
import ApiClient from '../ApiClient';

// com arquivo vai como multipart: os passos e os perfis seguem como texto JSON
const toPayload = (attributes, media, removeMedia) => {
  if (!media) return { announcement: attributes, remove_media: removeMedia };
  const form = new FormData();
  Object.entries(attributes).forEach(([key, value]) => {
    if (value === null || value === undefined) return;
    const text =
      key === 'steps' || key === 'audience_profile_ids'
        ? JSON.stringify(value)
        : String(value);
    form.append(`announcement[${key}]`, text);
  });
  form.append('media', media, media.name || 'midia');
  return form;
};

class AnnouncementsAPI extends ApiClient {
  constructor() {
    super('outsider/announcements', { accountScoped: true });
  }

  list({ manage = false } = {}) {
    return axios.get(this.url, { params: manage ? { manage: true } : {} });
  }

  show(id) {
    return axios.get(`${this.url}/${id}`);
  }

  profiles() {
    return axios.get(`${this.url}/profiles`);
  }

  create(attributes, media) {
    return axios.post(this.url, toPayload(attributes, media, false));
  }

  update(id, attributes, media, removeMedia = false) {
    return axios.patch(
      `${this.url}/${id}`,
      toPayload(attributes, media, removeMedia)
    );
  }

  remove(id) {
    return axios.delete(`${this.url}/${id}`);
  }

  seen(id, { tour = false } = {}) {
    return axios.post(`${this.url}/${id}/seen`, { tour });
  }

  reset(id) {
    return axios.post(`${this.url}/${id}/reset`);
  }
}

export default new AnnouncementsAPI();
