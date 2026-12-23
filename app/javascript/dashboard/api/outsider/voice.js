/* global axios */
// OUTSIDER: telefonia (Entrega 22). Telefone do navegador (voice/me, voice/lookup) e as telas do CRM
// (Configurações > Telefonia, metas de ligação, ligações e painel).
import ApiClient from '../ApiClient';

class VoiceAPI extends ApiClient {
  constructor() {
    super('outsider', { accountScoped: true });
  }

  me() {
    return axios.get(`${this.url}/voice/me`);
  }

  // colegas com ramal e quem está conectado (Entrega 23)
  team() {
    return axios.get(`${this.url}/voice/team`);
  }

  // OUTSIDER (técnicos): as ligações da pessoa (aba Recentes do Meu telefone)
  recent() {
    return axios.get(`${this.url}/voice/recent`);
  }

  // OUTSIDER (app Somos Chat): histórico da aba Recentes (kind all/out/in/missed; user_id só vale para administrador)
  history(params = {}) {
    return axios.get(`${this.url}/voice/history`, { params });
  }

  // OUTSIDER (push com o app fechado): o telefone está na frente (renovado a cada poucos segundos) ou foi para o fundo
  front(client, front, mobile) {
    return axios.post(`${this.url}/voice/front`, {
      client,
      front: front ? 1 : 0,
      mobile: mobile ? 1 : 0,
    });
  }

  lookup(number) {
    return axios.get(`${this.url}/voice/lookup`, { params: { number } });
  }

  // Entrega 26: a ligação em andamento, achada pelo número e pela hora em que começou no telefone; changes:
  // { contact_id } (cadastro do cliente) e/ou { opportunity_id } (negócio; vazio desvincula)
  updateCall(number, startedAt, changes) {
    return axios.patch(`${this.url}/voice/call`, {
      number,
      started_at: startedAt,
      ...changes,
    });
  }

  // avisos do sussurro entre os telefones (Outsider::Voice::Signals)
  signal(type, toUserId, data = {}) {
    return axios.post(`${this.url}/voice/signal`, {
      type,
      to_user_id: toUserId,
      data,
    });
  }

  // vincula (ou desvincula, sem opportunityId) uma ligação a um negócio, em Telefonia > Ligações
  linkCall(callId, opportunityId) {
    return axios.patch(`${this.url}/crm/calls/${callId}/link`, {
      opportunity_id: opportunityId || '',
    });
  }

  // aba Ligações do negócio
  getOpportunityCalls(opportunityId) {
    return axios.get(`${this.url}/crm/opportunities/${opportunityId}/calls`);
  }

  // Telefonia > URA (só administradores)
  getIvrFlows() {
    return axios.get(`${this.url}/crm/ivr_flows`);
  }

  getIvrFlow(id) {
    return axios.get(`${this.url}/crm/ivr_flows/${id}`);
  }

  createIvrFlow(name) {
    return axios.post(`${this.url}/crm/ivr_flows`, { name });
  }

  updateIvrFlow(id, flow) {
    return axios.patch(`${this.url}/crm/ivr_flows/${id}`, flow);
  }

  deleteIvrFlow(id) {
    return axios.delete(`${this.url}/crm/ivr_flows/${id}`);
  }

  uploadIvrAudio(id, file) {
    const form = new FormData();
    form.append('file', file, file.name || 'audio.webm');
    return axios.post(`${this.url}/crm/ivr_flows/${id}/audios`, form);
  }

  // OUTSIDER (voz da URA): prévia da voz da central (a central gera; 202 enquanto não chega)
  previewIvrVoice(params) {
    return axios.post(`${this.url}/crm/ivr_flows/voice_preview`, params);
  }

  getIvrVoicePreview(id) {
    return axios.get(`${this.url}/crm/ivr_flows/voice_preview`, {
      params: { id },
      responseType: 'blob',
    });
  }

  getSettings() {
    return axios.get(`${this.url}/crm/voice_settings`);
  }

  updateSettings(settings) {
    return axios.patch(`${this.url}/crm/voice_settings`, { settings });
  }

  getGoals(month) {
    return axios.get(`${this.url}/crm/call_goals`, { params: { month } });
  }

  updateGoals(month, users) {
    return axios.patch(`${this.url}/crm/call_goals`, { month, users });
  }

  getCalls(params) {
    return axios.get(`${this.url}/crm/calls`, { params });
  }

  // painel (wallboard) da Telefonia: period = today | yesterday | week | last_week | month | last_month |
  // custom (com from e to)
  getWallboard(params) {
    return axios.get(`${this.url}/crm/calls/wallboard`, { params });
  }

  // Entrega 24: kind = pdf | calls | agents | days; source = history (lista de Ligações com os filtros)
  exportCalls(params) {
    return axios.get(`${this.url}/crm/calls/export`, {
      params,
      responseType: 'blob',
    });
  }

  // gravação feita pelo telefone, enviada no fim da ligação (Entrega 24)
  // parties: quem estava na ligação, [{ number, started_at }], o cliente primeiro
  uploadRecording(blob, parties) {
    const form = new FormData();
    const extension = blob.type.includes('ogg') ? 'ogg' : 'webm';
    form.append('file', blob, `ligacao.${extension}`);
    form.append('parties', JSON.stringify(parties));
    return axios.post(`${this.url}/voice/recording`, form);
  }

  deleteRecording(callId) {
    return axios.delete(`${this.url}/crm/calls/${callId}/recording`);
  }

  // Entrega 25: tela de gravações (month = AAAA-MM, user_id, q) e encaminhar uma gravação para um contato
  getRecordings(params) {
    return axios.get(`${this.url}/crm/call_recordings`, { params });
  }

  getRecordingForwardOptions(callId, params) {
    return axios.get(`${this.url}/crm/call_recordings/${callId}/forward`, {
      params,
    });
  }

  forwardRecording(callId, payload) {
    return axios.post(
      `${this.url}/crm/call_recordings/${callId}/forward`,
      payload
    );
  }
}

export default new VoiceAPI();
