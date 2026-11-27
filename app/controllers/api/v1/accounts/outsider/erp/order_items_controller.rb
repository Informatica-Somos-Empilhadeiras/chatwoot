# OUTSIDER: os itens de uma OS já gravada no ERP, editados pelo painel (Outsider::Erp::Orders::ItemsEditor). Exige
# "Nova OS pelo chat" ligada nas Configurações (na unidade liberada) e "Usa" na linha "Nova OS pelo chat" do perfil.
# Recebe a lista inteira como ficou na tela; responde quantos itens entraram, mudaram e saíram.
class Api::V1::Accounts::Outsider::Erp::OrderItemsController < Api::V1::Accounts::Outsider::Erp::BaseController
  before_action :ensure_orders_enabled

  rescue_from(::Outsider::Erp::Orders::ItemsEditor::Invalid) do |error|
    render json: { error: 'invalid', reason: error.message }, status: :unprocessable_entity
  end
  rescue_from(::Outsider::Erp::Orders::ItemsEditor::Disabled) { render json: { error: 'items_disabled' }, status: :forbidden }

  def update
    return render json: { error: 'items_forbidden' }, status: :forbidden unless can_create_order?

    items = params.permit(items: [:item, :codigo, :quantidade, :preco])[:items]
    result = ::Outsider::Erp::Orders::ItemsEditor.new(Current.account, user: Current.user).call(params[:company], params[:number], items)
    render json: result
  end
end
