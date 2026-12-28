# OUTSIDER (app Somos Chat): os favoritos do telefone de quem está logado (Outsider::PhoneFavorite).
#   index: a lista, com a foto de agora do colega (ramal) ou do contato (número).
#   create: marca um; com items, marca vários de uma vez (os que estavam guardados no aparelho antes desta versão).
#   remove: desmarca pelo número.
class Api::V1::Accounts::Outsider::PhoneFavoritesController < Api::V1::Accounts::BaseController
  before_action :check_phone_access

  def index
    render json: { favorites: rows }
  end

  def create
    list = params.key?(:items) ? Array(params[:items]) : [params]
    list.first(favorite_class::MAX_PER_USER).each do |item|
      add(item[:number], item[:name]) if item.respond_to?(:key?)
    end
    render json: { favorites: rows }
  end

  def remove
    number = params.require(:number)
    scope.select { |favorite| favorite_class.same?(favorite.number, number) }.each(&:destroy!)
    render json: { favorites: rows }
  end

  private

  def favorite_class = ::Outsider::PhoneFavorite

  def scope
    favorite_class.where(account_id: Current.account.id, user_id: Current.user.id)
  end

  def add(number, name)
    current = scope.ordered.to_a
    return if favorite_class.digits(number).empty? || current.size >= favorite_class::MAX_PER_USER
    return if current.any? { |favorite| favorite_class.same?(favorite.number, number) }

    scope.create!(number: number, name: name.to_s.strip.first(160).presence, position: (current.last&.position || 0) + 1)
  rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique
    nil
  end

  def rows
    scope.ordered.map do |favorite|
      person = colleague(favorite.number)
      contact = person ? nil : ::Outsider::Voice::PhoneNumber.find_contact(Current.account, favorite.number)
      { number: favorite.number, name: person&.name || contact&.name.presence || favorite.name.to_s,
        thumbnail: (person || contact)&.avatar_url.to_s, extension: person.present? }
    end
  end

  def colleague(number)
    user_id = settings.user_id_for_extension(number)
    user_id && Current.account.users.find_by(id: user_id)
  end

  def settings
    @settings ||= ::Outsider::Voice::Settings.new(Current.account)
  end

  def check_phone_access
    return if ::Outsider::Access.for(Current.account_user).allows?('phone', 'use')

    render json: { error: 'forbidden', outsider_access: 'phone' }, status: :forbidden
  end
end
