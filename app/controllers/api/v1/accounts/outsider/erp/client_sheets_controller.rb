# OUTSIDER (Contatos > Empresas): a lista de empresas (clientes do ERP das unidades, com a busca da lista de clientes) e a
# página de uma empresa (Outsider::Erp::ClientSheet). brief=1: só o cadastro e as compras (o cartão da empresa na
# página da pessoa e no painel do chat).
class Api::V1::Accounts::Outsider::Erp::ClientSheetsController < Api::V1::Accounts::Outsider::Erp::BaseController
  LIST_LIMIT = 60

  rescue_from(::Outsider::Erp::ClientSheet::NotFound) { render json: { error: 'not_found' }, status: :not_found }
  rescue_from(ArgumentError) { |error| render json: { error: 'invalid', field: error.message }, status: :unprocessable_entity }

  def index # rubocop:disable Metrics/AbcSize
    company = settings.companies.include?(params[:company].to_s) ? params[:company].to_s : nil
    rows = ::Outsider::Erp::Customers.new(Current.account).directory(params[:q], company: company, limit: LIST_LIMIT)
    people = ::Outsider::Erp::Records::ContactFinder.new(Current.account).for_clients(rows.map { |row| [row['empresa'], row['codigo']] })
    render json: { companies: settings.companies.map { |item| { key: item, name: settings.company_names[item].presence || item } },
                   payload: rows.map { |row| row.merge('contact_id' => people.dig([row['empresa'], row['codigo']], 'contact_id')) } }
  end

  # brief=1: o cartão da empresa; sem ele, a página inteira com a parte do CRM e do chat (Outsider::People#company)
  def show # rubocop:disable Metrics/AbcSize
    sheet = ::Outsider::Erp::ClientSheet.new(Current.account, user: Current.user)
    return render json: sheet.brief(params[:company], params[:code]) if params[:brief].to_s == '1'

    data = sheet.build(params[:company], params[:code])
    ids = Array(data['pessoas']).pluck('id')
    extra = ::Outsider::People.new(Current.account_user).company(data['empresa'], data['codigo'], ids).stringify_keys
    render json: data.merge(extra, 'followup_write_companies' => settings.followup_write_enabled? ? settings.followup_companies : [])
  end
end
