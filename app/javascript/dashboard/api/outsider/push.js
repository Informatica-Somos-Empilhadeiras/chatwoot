/* global axios */
// OUTSIDER: aviso novo no navegador e no celular (Configurações > Notificações).
// Ver app/controllers/api/v1/accounts/outsider/push_controller.rb
import ApiClient from '../ApiClient';

class OutsiderPushAPI extends ApiClient {
  constructor() {
    super('outsider', { accountScoped: true });
  }

  get() {
    return axios.get(`${this.url}/push`);
  }

  update(prefs) {
    return axios.patch(`${this.url}/push`, { prefs });
  }

  register(data) {
    return axios.post(`${this.url}/push/devices`, data);
  }

  unregister(deviceId) {
    return axios.delete(`${this.url}/push/devices/${deviceId}`);
  }

  permission(permission) {
    return axios.post(`${this.url}/push/permission`, { permission });
  }

  test() {
    return axios.post(`${this.url}/push/test`);
  }

  remind(userId) {
    return axios.post(`${this.url}/push/remind/${userId}`);
  }

  // OUTSIDER (push no celular): a ativação que falhou neste aparelho (passo e erro do navegador)
  problem(data) {
    return axios.post(`${this.url}/push/problem`, data);
  }

  // "Testar ligação com o app fechado": o aviso chega daqui a alguns segundos; path é a tela que abre ao tocar
  callTest(path) {
    return axios.post(`${this.url}/push/call_test`, { path });
  }

  callTestStatus(id) {
    return axios.get(`${this.url}/push/call_test/${id}`);
  }

  // administradores: os últimos avisos de ligação e onde cada um parou
  wakeLog() {
    return axios.get(`${this.url}/push/wake_log`);
  }
}

export default new OutsiderPushAPI();
