# OUTSIDER: base da API da integração com o ERP (ver app/services/outsider/erp/settings.rb). Sessão, conta e papel vêm do
# Chatwoot; o perfil de acesso (tela "erp") já barrou quem não vê e, para quem só vê, o que grava (Outsider::Access::ApiGuard).
class Api::V1::Accounts::Outsider::Erp::BaseController < Api::V1::Accounts::BaseController
  before_action :ensure_erp_enabled

  rescue_from(::Outsider::Erp::Snapshot::Loading) { render json: { error: 'loading' }, status: :accepted }
  rescue_from(::Outsider::Erp::Client::Error) do |error|
    render json: { error: 'erp_unavailable', message: error.message }, status: :service_unavailable
  end

  private

  def settings
    @settings ||= ::Outsider::Erp::Settings.new(Current.account)
  end

  def orders
    @orders ||= ::Outsider::Erp::ServiceOrders.new(Current.account)
  end

  def ensure_erp_enabled
    render json: { error: 'erp_disabled' }, status: :forbidden unless settings.enabled?
  end

  # quadro e busca de OS: somem com "Mostrar ordens de serviço" desligado (ficam só os orçamentos)
  def ensure_orders_enabled
    render json: { error: 'orders_disabled' }, status: :forbidden unless settings.orders_enabled?
  end

  def ensure_erp_admin
    render json: { error: 'erp_admin_only' }, status: :forbidden unless Current.account_user.administrator?
  end

  # OUTSIDER (Agenda): Modelos de relatório: administrador ou quem usa "Relatórios e desempenho completos" no perfil
  def ensure_template_editor = allows_screen?('reports_full', 'use') || ensure_erp_admin

  def contact
    @contact ||= Current.account.contacts.find(params.require(:contact_id))
  end

  # gravar na OS: gravação ligada + "Usa" na aba Ordens de serviço do perfil (que nunca passa da tela "erp") e na linha
  # "Quadro de OS (Kanban)" (mexer no quadro e no Editar OS)
  def can_edit?
    settings.write_enabled? && allows_screen?('erp_orders', 'use') && allows_screen?('erp_order_board', 'use')
  end

  # acesso de uso da integração (ver/editar), sem exigir a flag de escrita — para buscas de apoio (produtos, listas)
  def can_use_erp?
    ::Outsider::Access.for(Current.account_user).allows?('erp', 'use')
  end

  # criar orçamento no ERP: flag própria (desligada por padrão) + "Usa" na aba Orçamentos do perfil
  def can_create_quote?
    settings.quote_write_enabled? && allows_screen?('erp_quotes', 'use')
  end

  # cadastrar cliente no ERP: flag própria (desligada por padrão) + "Usa" no Cadastro de clientes do perfil
  def can_register_client?
    settings.client_write_enabled? && allows_screen?('erp_clients', 'use')
  end

  # OS feita no chat (Outsider::Erp::OrderDraft): Nova OS e Converter em OS ligadas nas Configurações + "Usa" na linha do
  # perfil de acesso de cada uma
  def can_create_order? = settings.order_create_enabled? && allows_screen?('erp_order_create', 'use')
  def can_convert_quote? = settings.quote_convert_enabled? && allows_screen?('erp_quote_convert', 'use')
  # liberar a OS para a separação do estoque: função ligada + "Usa" na linha própria do perfil
  def can_release_order? = settings.order_release_enabled? && allows_screen?('erp_order_release', 'use')

  # abas da seção ERP no perfil de acesso (erp_quotes, erp_orders, erp_sales)
  def allows_screen?(screen, level = 'view')
    ::Outsider::Access.for(Current.account_user).allows?(screen, level)
  end
end
