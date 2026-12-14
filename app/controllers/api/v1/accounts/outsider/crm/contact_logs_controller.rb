# OUTSIDER (Agenda): "Registrar contato" (Outsider::Crm::ContactRecorder) e os contatos registrados de uma pessoa ou de
# um negócio (aba Ligações do negócio mostra o resultado de cada ligação; a página da pessoa, os últimos contatos).
class Api::V1::Accounts::Outsider::Crm::ContactLogsController < Api::V1::Accounts::Outsider::Crm::BaseController
  LIMIT = 50

  rescue_from(::Outsider::Crm::ContactRecorder::Forbidden) { render_forbidden }

  def index
    logs = ::Outsider::Crm::ContactLog.where(account_id: Current.account.id).includes(:user, :next_task)
    logs = if params[:opportunity_id].present?
             logs.where(opportunity_id: visible_opportunity(params[:opportunity_id]).id)
           else
             logs.where(contact_id: Current.account.contacts.find(params.require(:contact_id)).id)
           end
    render json: { payload: logs.order(created_at: :desc).limit(LIMIT).map { |log| self.class.log_json(log) } }
  end

  def create
    log = ::Outsider::Crm::ContactRecorder.new(Current.account_user, access: crm_access).record(record_params)
    render json: self.class.log_json(log), status: :created
  end

  def self.log_json(log)
    log.slice(:id, :contact_id, :opportunity_id, :task_id, :call_id, :result, :note, :erp_ref, :erp_status, :erp_message,
              :next_at, :next_note, :next_task_id, :next_done_at, :created_at).merge(
                user: ::Outsider::Crm::Serializer.user(log.user), result_label: ::Outsider::Crm::ContactLog.human_result(log.result)
              )
  end

  private

  def visible_opportunity(id)
    opportunity = crm_access.opportunities(crm_scope(::Outsider::Crm::Opportunity)).find(id)
    raise ::Outsider::Crm::ContactRecorder::Forbidden unless crm_access.view_opportunity?(opportunity)

    opportunity
  end

  def record_params
    params.permit(:contact_id, :opportunity_id, :task_id, :callback_log_id, :call_id, :result, :note, :conclude_erp,
                  erp: %i[empresa origem codigo_origem sequencia serie cliente_codigo cliente kind],
                  next: %i[at note assignee_id]).to_h
  end
end
