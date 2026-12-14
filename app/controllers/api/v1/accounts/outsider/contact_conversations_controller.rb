# OUTSIDER (Contatos): "Abrir conversa" (Outsider::ContactConversation): devolve a conversa aberta do contato, reabre a
# última ou cria uma nova. Segue a linha "Conversas" do perfil de acesso.
class Api::V1::Accounts::Outsider::ContactConversationsController < Api::V1::Accounts::BaseController
  def create
    contact = Current.account.contacts.find(params.require(:contact_id))
    render json: ::Outsider::ContactConversation.new(Current.account_user, contact).open(inbox_id: params[:inbox_id].presence)
  rescue ::Outsider::ContactConversation::NoInbox
    render json: { error: 'no_inbox' }, status: :unprocessable_entity
  end
end
