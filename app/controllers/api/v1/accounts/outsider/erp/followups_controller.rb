# OUTSIDER (Agenda): follow-ups do ERP (Outsider::Erp::Followups), só leitura: os de um documento (aba Follow-ups do
# painel do orçamento, OS, pedido, contrato e fatura; com docs[] = toda a corrente, "de todo o processo"), os de um cliente
# (client=empresa:código) e a lista Reativar da Agenda (clientes há N dias sem comprar, Outsider::Erp::Reactivation).
class Api::V1::Accounts::Outsider::Erp::FollowupsController < Api::V1::Accounts::Outsider::Erp::BaseController
  rescue_from(ArgumentError) { |error| render json: { error: 'invalid', field: error.message }, status: :unprocessable_entity }

  # docs[]=kind:empresa:número (um ou a corrente toda), client=empresa:código, view (padrão: todos)
  def index
    filters = { view: params[:view].presence || 'all', docs: docs, clients: clients, limit: 200 }
    raise ArgumentError, 'docs' if filters[:docs].nil? && filters[:clients].nil?

    render json: { payload: reader.list(filters), write_companies: settings.followup_companies,
                   write_enabled: settings.followup_write_enabled? && allows_screen?('erp', 'use') }
  end

  # mine=1: só os clientes em que a pessoa foi a vendedora (código do ERP dela)
  def reactivate
    seller = mine? ? Integer(settings.data['user_erp_ids'].to_h[Current.user.id.to_s].to_s, exception: false) : nil
    return render json: { days: settings.reactivate_days, items: [], no_code: true } if mine? && seller.nil?

    render json: ::Outsider::Erp::Reactivation.new(Current.account).list(seller: seller)
  end

  private

  def reader = ::Outsider::Erp::Followups.new(Current.account)

  def mine? = params[:mine].to_s == '1' || (!manager? && params[:mine].to_s != '0')

  def manager?
    Current.account_user.administrator? || ::Outsider::Crm::Access.new(Current.account_user).manager?
  end

  def docs
    list = Array(params[:docs]).first(20).filter_map do |value|
      kind, company, number = value.to_s.split(':', 3)
      [company, kind, number.to_i] if ::Outsider::Erp::Followups::ORIGINS.key?(kind) && number.to_i.positive?
    end
    list.presence
  end

  def clients
    company, code = params[:client].to_s.split(':', 2)
    company.present? && code.to_i.positive? ? [[company, code.to_i]] : nil
  end
end
