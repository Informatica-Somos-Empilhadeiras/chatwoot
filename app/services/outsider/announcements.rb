# OUTSIDER: Novidades para a equipe (menu Novidades, janela ao entrar e passo a passo com foco).
#
# - Quem vê: os perfis de acesso escolhidos na novidade (vazio = todos). Administrador do Chatwoot usa o perfil
#   Administrador (Outsider::Access::Resolver).
# - Nova: publicada, dentro do período e ainda não vista pela pessoa (ou vista antes do "Mostrar de novo para todos").
# - Janela ao entrar: as novas com "Janela ao entrar" ligada, em ordem (fixadas primeiro); a pessoa só fecha depois de
#   passar por todas, e cada uma conta como vista quando aparece.
# - A página guarda o histórico: tudo o que já começou, mesmo fora do período.
class Outsider::Announcements
  class Invalid < StandardError; end

  attr_reader :account_user

  def initialize(account_user)
    @account_user = account_user
    @account = account_user.account
    @user = account_user.user
  end

  def admin? = @account_user.administrator?

  def profile_id
    @profile_id ||= Outsider::Access.for(@account_user).profile&.id
  end

  def visible
    @visible ||= scope.published.ordered.select { |item| item.started? && item.for_profile?(profile_id) }
  end

  def list(manage: false)
    items = manage && admin? ? scope.ordered.to_a : visible
    views = own_views(items.map(&:id))
    counts = manage && admin? ? seen_counts(items) : {}
    items.map { |item| item_json(item, views[item.id], counts[item.id]) }
  end

  def unseen_count
    views = own_views(visible.map(&:id))
    visible.count { |item| fresh?(item, views[item.id]) }
  end

  def find(id) = scope.find(id)

  def seen!(id, tour: false)
    item = visible.find { |row| row.id == id.to_i } || raise(ActiveRecord::RecordNotFound)
    view = Outsider::AnnouncementView.find_or_initialize_by(announcement_id: item.id, user_id: @user.id)
    view.account_id = @account.id
    view.seen_at = Time.current
    view.tour_done_at = Time.current if tour
    view.save!
    item_json(item, view, nil)
  end

  def save(item, attrs, media: nil, remove_media: false)
    item ||= scope.new(created_by_id: @user.id)
    item.assign_attributes(clean(attrs))
    item.published_at ||= Time.current if item.published?
    item.media.purge_later if remove_media && item.media.attached? && media.blank?
    item.media.attach(media) if media.present?
    raise Invalid, item.errors.full_messages.to_sentence unless item.save

    detail(item)
  end

  def reset!(item)
    item.update!(reset_at: Time.current)
    detail(item)
  end

  # editor: a novidade com quem viu e quem falta (pessoas da conta que estão no público dela)
  def detail(item)
    views = Outsider::AnnouncementView.where(announcement_id: item.id).index_by(&:user_id)
    people = audience(item).map do |member|
      view = views[member.user_id]
      seen = view && (item.reset_at.nil? || view.seen_at >= item.reset_at)
      { id: member.user_id, name: member.user.name, seen: !!seen, seen_at: seen ? view.seen_at.iso8601 : nil,
        tour_done: !!(seen && view.tour_done_at) }
    end
    item_json(item, views[@user.id], people.count { |row| row[:seen] }).merge(people: people.sort_by { |row| [row[:seen] ? 1 : 0, row[:name].to_s] })
  end

  def profiles
    Outsider::Access::Defaults.new(@account).ensure!.order(:id).map { |profile| { id: profile.id, name: profile.name, kind: profile.kind } }
  end

  private

  def scope = Outsider::Announcement.where(account_id: @account.id).with_attached_media

  def own_views(ids)
    Outsider::AnnouncementView.where(announcement_id: ids, user_id: @user.id).index_by(&:announcement_id)
  end

  def seen?(item, view)
    view.present? && (item.reset_at.nil? || view.seen_at >= item.reset_at)
  end

  def fresh?(item, view)
    item.published? && (item.ends_on.nil? || item.ends_on >= Time.zone.today) && !seen?(item, view)
  end

  def audience(item)
    @account.account_users.includes(:user).select do |member|
      next false unless member.user

      item.for_profile?(Outsider::Access.for(member).profile&.id)
    end
  end

  def seen_counts(items)
    ids = items.map(&:id)
    Outsider::AnnouncementView.where(announcement_id: ids).pluck(:announcement_id, :seen_at).each_with_object(Hash.new(0)) do |(id, at), memo|
      item = items.find { |row| row.id == id }
      memo[id] += 1 if item.reset_at.nil? || at >= item.reset_at
    end
  end

  def clean(attrs)
    attrs = attrs.to_h.deep_stringify_keys
    out = attrs.slice('title', 'kind', 'body', 'status', 'action_label', 'action_path', 'starts_on', 'ends_on')
    %w[show_popup pinned].each { |key| out[key] = ActiveModel::Type::Boolean.new.cast(attrs[key]) if attrs.key?(key) }
    out['audience_profile_ids'] = Array(attrs['audience_profile_ids']).map(&:to_i).select(&:positive?).uniq if attrs.key?('audience_profile_ids')
    out['steps'] = clean_steps(attrs['steps']) if attrs.key?('steps')
    out['starts_on'] = out['starts_on'].presence if out.key?('starts_on')
    out['ends_on'] = out['ends_on'].presence if out.key?('ends_on')
    out
  end

  def clean_steps(value)
    value = JSON.parse(value) if value.is_a?(String)
    Array(value).first(Outsider::Announcement::MAX_STEPS).map do |step|
      step = step.to_h.stringify_keys
      anchor = step['anchor'].is_a?(Hash) ? step['anchor'].stringify_keys.slice('selector', 'text', 'label', 'fallback', 'path') : nil
      { 'title' => step['title'].to_s.strip.first(120), 'text' => step['text'].to_s.strip.first(1000),
        'route' => step['route'].to_s.strip.first(300).presence, 'anchor' => anchor.presence }.compact
    end
  rescue JSON::ParserError
    []
  end

  def item_json(item, view, seen_count)
    {
      id: item.id, title: item.title, kind: item.kind, body: item.body.to_s, status: item.status,
      show_popup: item.show_popup, pinned: item.pinned, audience_profile_ids: Array(item.audience_profile_ids),
      steps: Array(item.steps), action_label: item.action_label, action_path: item.action_path,
      starts_on: item.starts_on&.iso8601, ends_on: item.ends_on&.iso8601,
      published_at: item.published_at&.iso8601, created_at: item.created_at&.iso8601,
      media_url: item.media_url, media_kind: item.media_kind,
      seen: seen?(item, view), fresh: fresh?(item, view), popup: item.popup_today? && fresh?(item, view),
      tour_done: !!(seen?(item, view) && view&.tour_done_at), seen_count: seen_count
    }.compact
  end
end
