# OUTSIDER: relatório de desempenho dos técnicos (aba de relatório da seção ERP, Outsider::Erp::TechnicianReport). Ver
# pede a linha "Desempenho dos técnicos" do perfil de acesso; a comissão e as metas só o administrador muda. Sem a linha
# "Relatórios e desempenho completos", a pessoa vê só os pedidos em que é a vendedora (Outsider::Erp::TechnicianReport::SellerFilter).
class Api::V1::Accounts::Outsider::Reports::TechniciansController < Api::V1::Accounts::BaseController
  before_action :ensure_erp
  before_action :ensure_report_access
  before_action :ensure_admin, only: :update

  rescue_from(ArgumentError, Date::Error) { |error| render json: { error: 'invalid', field: error.message }, status: :unprocessable_entity }
  rescue_from(::Outsider::Erp::Client::Error) do |error|
    render json: { error: 'erp_unavailable', message: error.message }, status: :service_unavailable
  end
  rescue_from(::Outsider::Erp::Settings::Invalid) { |error| render json: { error: 'invalid', fields: error.errors }, status: :unprocessable_entity }

  # from/to (data da nota, aaaa-mm-dd; padrão: o mês atual) e companies[] (padrão: todas as unidades)
  def show
    from = date(:from, Date.current.beginning_of_month)
    to = date(:to, Date.current)
    companies = Array(params[:companies]).map(&:to_s)
    report = ::Outsider::Erp::TechnicianReport.new(Current.account).build(from: from, to: to, companies: companies, seller: seller_code)
    render json: report.merge('pode_configurar' => Current.account_user.administrator?, 'metas' => seller_code ? {} : settings.report_goals,
                              'tipos_fora_da_soma' => settings.report_excluded_types, 'escopo' => scope_json)
  end

  # report_commission_pct, report_goals ({ "NOME" => meta em R$ }) e report_excluded_types (tipos de atendimento fora da soma)
  def update
    settings.update(params.permit(:report_commission_pct, report_goals: {}, report_excluded_types: []).to_h)
    render json: { comissao_pct: settings.report_commission_pct, metas: settings.report_goals, tipos_fora_da_soma: settings.report_excluded_types }
  end

  private

  # OUTSIDER (vendedor vê só os dele): sem a linha "Relatórios e desempenho completos" do perfil, o código do ERP da pessoa
  # (Configurações > pessoas do chat x código do ERP); sem código, 0 (não vê nenhum pedido). Administrador vê todos.
  def seller_code
    return @seller_code if defined?(@seller_code)

    @seller_code = if Current.account_user.administrator? ||
                      ::Outsider::Access.for(Current.account_user).allows?('reports_full', 'use')
                     nil
                   else
                     Integer(settings.data['user_erp_ids'].to_h[Current.user.id.to_s].to_s, exception: false).to_i
                   end
  end

  def scope_json
    return { 'todos' => true } unless seller_code

    { 'todos' => false, 'vendedor_codigo' => seller_code, 'sem_codigo' => seller_code.zero?, 'nome' => Current.user.name }
  end

  def date(key, fallback) = params[key].present? ? Date.iso8601(params[key].to_s) : fallback

  def settings = @settings ||= ::Outsider::Erp::Settings.new(Current.account)

  def ensure_erp
    render json: { error: 'erp_disabled' }, status: :forbidden unless settings.enabled?
  end

  def ensure_report_access
    allowed = ::Outsider::Access.for(Current.account_user).allows?('reports_technicians', 'view')
    render json: { error: 'reports_forbidden' }, status: :forbidden unless allowed
  end

  def ensure_admin
    render json: { error: 'reports_admin_only' }, status: :forbidden unless Current.account_user.administrator?
  end
end
