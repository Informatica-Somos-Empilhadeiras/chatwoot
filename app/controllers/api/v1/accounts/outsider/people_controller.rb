# OUTSIDER (Contatos > Pessoas): a lista só de pessoas e a página de uma pessoa (Outsider::People). Segue a linha
# "Contatos" do perfil de acesso (Outsider::Access::Catalog); o que vem do CRM e do ERP respeita o acesso a cada um.
class Api::V1::Accounts::Outsider::PeopleController < Api::V1::Accounts::BaseController
  def index
    render json: service.directory(query: params[:q], filter: params[:filter], page: params[:page], company: params[:company],
                                   label: params[:label])
  end

  # brief=1: o painel do contato no chat
  def show
    render json: service.page(Current.account.contacts.find(params[:id]), brief: params[:brief].to_s == '1')
  end

  private

  def service = ::Outsider::People.new(Current.account_user)
end
