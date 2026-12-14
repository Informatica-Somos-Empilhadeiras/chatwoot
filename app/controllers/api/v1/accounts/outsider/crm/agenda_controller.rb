# OUTSIDER (Agenda): CRM > Agenda (antes Tarefas). Tarefas do CRM, retornos marcados, follow-ups do ERP e ligações
# perdidas numa lista só (Outsider::Crm::Agenda). view: overdue | today | week | open | done; assignee: me | all | id
# (os dos outros só para gestor e administrador).
class Api::V1::Accounts::Outsider::Crm::AgendaController < Api::V1::Accounts::Outsider::Crm::BaseController
  def index
    render json: ::Outsider::Crm::Agenda.new(Current.account_user, access: crm_access).build(view: params[:view], assignee: params[:assignee])
  end
end
