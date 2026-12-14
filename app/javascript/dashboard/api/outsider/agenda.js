/* global axios */
// OUTSIDER (Agenda e contatos): CRM > Agenda, "Registrar contato", follow-ups do ERP, Contatos > Pessoas e Empresas e o
// "Abrir conversa" (config/initializers/outsider_agenda.rb).
import ApiClient from '../ApiClient';

class AgendaAPI extends ApiClient {
  constructor() {
    super('outsider', { accountScoped: true });
  }

  // view: overdue | today | week | open | done; assignee: me | all | id
  agenda(params) {
    return axios.get(`${this.url}/crm/agenda`, { params });
  }

  contactLogs(params) {
    return axios.get(`${this.url}/crm/contact_logs`, { params });
  }

  recordContact(data) {
    return axios.post(`${this.url}/crm/contact_logs`, data);
  }

  // docs: ['quotes:somosemp:2835', ...] (o documento ou a corrente toda) ou client: 'somosemp:700'
  followups(params) {
    return axios.get(`${this.url}/erp/followups`, { params });
  }

  reactivate(params) {
    return axios.get(`${this.url}/erp/followups/reactivate`, { params });
  }

  companies(params) {
    return axios.get(`${this.url}/erp/client_sheets`, { params });
  }

  company(company, code, params) {
    return axios.get(`${this.url}/erp/client_sheets/${company}/${code}`, {
      params,
    });
  }

  people(params) {
    return axios.get(`${this.url}/people`, { params });
  }

  // brief: 1 no painel do contato no chat (sem os últimos contatos)
  person(id, params) {
    return axios.get(`${this.url}/people/${id}`, { params });
  }

  // conversa aberta do contato; reabre a última ou cria uma nova
  openConversation(contactId, inboxId) {
    return axios.post(`${this.url}/contact_conversations`, {
      contact_id: contactId,
      inbox_id: inboxId || undefined,
    });
  }
}

export default new AgendaAPI();
