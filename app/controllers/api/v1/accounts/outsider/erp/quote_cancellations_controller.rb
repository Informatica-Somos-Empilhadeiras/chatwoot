# OUTSIDER: "Cancelar orçamento" e "Marcar como perdido" (status CANCELADO ou PERDIDO) no painel da seção ERP
# (Outsider::Erp::QuoteCanceller). Exige a gravação de orçamentos ligada nas Configurações e "Usa" na aba Orçamentos do perfil de acesso.
class Api::V1::Accounts::Outsider::Erp::QuoteCancellationsController < Api::V1::Accounts::Outsider::Erp::BaseController
  rescue_from(ArgumentError) { |error| render json: { error: 'invalid', reason: error.message }, status: :unprocessable_entity }
  rescue_from(::Outsider::Erp::QuoteCanceller::Invalid) do |error|
    render json: { error: 'invalid', reason: error.message }, status: :unprocessable_entity
  end
  rescue_from(::Outsider::Erp::QuoteCanceller::Disabled) { render json: { error: 'quote_write_disabled' }, status: :forbidden }

  def create
    return render json: { error: 'quote_forbidden' }, status: :forbidden unless can_create_quote?

    status = params[:status].presence || ::Outsider::Erp::QuoteCanceller::CANCELLED
    ::Outsider::Erp::QuoteCanceller.new(Current.account, user: Current.user).call(params[:company], params[:number], status)
    render json: { ok: true }
  end
end
