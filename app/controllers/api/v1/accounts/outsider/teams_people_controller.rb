# OUTSIDER: as pessoas da empresa na área Teams, para começar uma conversa nova (Outsider::Teams::Graph::Colleagues).
#   index: procura pelo nome ou e-mail (q); sem q, as primeiras em ordem alfabética.
#   chat: abre o chat com a pessoa e devolve a conversa, no formato da lista (Outsider::Teams::Graph::Json).
# Usa sempre a ligação de quem está pedindo: ninguém abre conversa em nome de outra pessoa.
class Api::V1::Accounts::Outsider::TeamsPeopleController < Api::V1::Accounts::BaseController
  before_action :require_link

  def index
    found = ::Outsider::Teams::Graph::Colleagues.new(my_link).search(params[:q].to_s.first(80))
    people = found[:people].map do |person|
      person.merge('photo' => ::Outsider::Teams::Graph::Json.photo(my_link, person['id'])).compact
    end
    render json: { payload: people, more: found[:more] }
  rescue ::Outsider::Teams::Graph::Client::Reconnect
    not_connected
  rescue ::Outsider::Teams::Graph::Client::Error => e
    render_error(e.status.to_i == 403 ? 'people_denied' : 'people_failed', :bad_gateway, e.message)
  end

  def chat
    thread = ::Outsider::Teams::Graph::Colleagues.new(my_link).chat_with(params[:id])
    render json: ::Outsider::Teams::Graph::Json.thread(thread)
  rescue ::Outsider::Teams::Graph::Colleagues::Unknown
    render_error('not_found', :not_found)
  rescue ::Outsider::Teams::Graph::Client::Reconnect
    not_connected
  rescue ::Outsider::Teams::Graph::Client::Error => e
    render_error('chat_failed', :bad_gateway, e.message)
  end

  private

  def my_link
    @my_link ||= ::Outsider::TeamsLink.active.find_by(account_id: Current.account.id, user_id: Current.user.id)
  end

  def require_link
    not_connected unless my_link
  end

  def not_connected
    render_error('not_connected', :unprocessable_entity)
  end

  def render_error(code, status, detail = nil)
    Rails.logger.warn("[outsider_teams_people] #{code}: #{detail}") if detail
    render json: { error: code, message: code }, status: status
  end
end
