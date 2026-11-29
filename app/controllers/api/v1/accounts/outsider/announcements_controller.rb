# OUTSIDER: Novidades (ver app/services/outsider/announcements.rb). Todos leem as do próprio perfil e marcam como vista;
# só o administrador cria, edita, apaga e vê quem viu.
class Api::V1::Accounts::Outsider::AnnouncementsController < Api::V1::Accounts::BaseController
  before_action :admin_only!, only: [:show, :create, :update, :destroy, :reset, :profiles]

  rescue_from ::Outsider::Announcements::Invalid do |error|
    render json: { error: error.message }, status: :unprocessable_entity
  end

  def index
    manage = ActiveModel::Type::Boolean.new.cast(params[:manage])
    render json: { items: service.list(manage: manage), unseen: service.unseen_count, admin: service.admin? }
  end

  def show
    render json: { item: service.detail(service.find(params[:id])) }
  end

  def create
    render json: { item: service.save(nil, announcement_params, media: params[:media], remove_media: false) }
  end

  def update
    render json: { item: service.save(service.find(params[:id]), announcement_params, media: params[:media],
                                                                                      remove_media: ActiveModel::Type::Boolean.new.cast(params[:remove_media])) }
  end

  def destroy
    service.find(params[:id]).destroy!
    head :no_content
  end

  def seen
    render json: { item: service.seen!(params[:id], tour: ActiveModel::Type::Boolean.new.cast(params[:tour])) }
  end

  def reset
    render json: { item: service.reset!(service.find(params[:id])) }
  end

  def profiles
    render json: { profiles: service.profiles }
  end

  private

  def service
    @service ||= ::Outsider::Announcements.new(Current.account_user)
  end

  # multipart (com arquivo) manda os passos e os perfis como texto JSON
  def announcement_params
    raw = params.require(:announcement)
    attrs = raw.permit(:title, :kind, :body, :status, :action_label, :action_path, :starts_on, :ends_on, :show_popup,
                       :pinned, :steps, audience_profile_ids: []).to_h
    attrs[:steps] = raw[:steps].is_a?(String) ? raw[:steps] : raw.to_unsafe_h[:steps] if raw.key?(:steps)
    if raw[:audience_profile_ids].is_a?(String)
      attrs[:audience_profile_ids] = begin
        JSON.parse(raw[:audience_profile_ids])
      rescue StandardError
        []
      end
    elsif raw.key?(:audience_profile_ids) && raw[:audience_profile_ids].blank?
      attrs[:audience_profile_ids] = []
    end
    attrs
  end

  def admin_only!
    return if Current.account_user&.administrator?

    render json: { error: 'administrator' }, status: :forbidden
  end
end
