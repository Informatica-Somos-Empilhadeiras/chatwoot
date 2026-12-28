# OUTSIDER: Configurações > Notificações (aviso novo no navegador e no celular).
#   Todos: o que me avisa (tudo ligado de início), meus aparelhos, ativar este aparelho e push de teste.
#   Administradores: a equipe, só se o push está ativo (nunca ativou ou bloqueou) e "Lembrar" a pessoa de ativar.
#   OUTSIDER (push no celular): a ativação que falhou (problem, aparece na equipe com o motivo), "Testar ligação com o
#   app fechado" (call_test) e, para administradores, os últimos avisos de ligação (wake_log: onde cada um parou).
#   OUTSIDER (app Android): register_app guarda o app Somos Chat como um aparelho a mais (endpoint "fcm:<token>").
class Api::V1::Accounts::Outsider::PushController < Api::V1::Accounts::BaseController
  before_action :check_administrator, only: [:remind, :wake_log]

  def show
    render json: payload
  end

  def update
    prefs = params.fetch(:prefs, {}).permit(*::Outsider::PushSetting::DEFAULTS.keys).to_h
    setting.prefs = setting.merged_prefs.merge(prefs.transform_values { |value| ActiveModel::Type::Boolean.new.cast(value) })
    setting.save!
    render json: payload
  end

  # este navegador ativou o push: guarda o aparelho na tabela do Chatwoot e o nome dele aqui
  def register
    attributes = params.permit(:endpoint, :p256dh, :auth).to_h
    return render json: { error: 'invalid' }, status: :unprocessable_entity if attributes.values_at('endpoint', 'p256dh', 'auth').any?(&:blank?)

    NotificationSubscriptionBuilder.new(user: Current.user, params: { subscription_type: 'browser_push',
                                                                      subscription_attributes: attributes }).perform
    remember_device(attributes['endpoint'])
    render json: payload
  end

  # o app Somos Chat entrou: o token do Firebase vira um aparelho da pessoa (o mesmo token em outra conta muda de dono)
  def register_app
    token = params.require(:token).to_s
    return render json: { error: 'invalid' }, status: :unprocessable_entity unless token.match?(/\A[\w:-]{20,4096}\z/)

    endpoint = "#{::Outsider::Push::Fcm::PREFIX}#{token}"
    NotificationSubscriptionBuilder.new(user: Current.user, params: { subscription_type: 'browser_push',
                                                                      subscription_attributes: { endpoint: endpoint, fcm_token: token } }).perform
    remember_device(endpoint)
    render json: { ok: true, firebase: ::Outsider::Push::Fcm.configured? }
  end

  def unregister
    subscription = Current.user.notification_subscriptions.browser_push.find(params[:device_id])
    key = ::Outsider::PushSetting.device_key(subscription.subscription_attributes['endpoint'])
    subscription.destroy!
    setting.update!(devices: (setting.devices || {}).except(key)) if setting.persisted?
    render json: payload
  end

  # o navegador respondeu "Bloquear" (ou não tem push): aparece para o administrador
  def permission
    value = params[:permission].to_s
    setting.update!(permission: value) if ::Outsider::PushSetting::PERMISSIONS.include?(value)
    head :no_content
  end

  def test
    sent = ::Outsider::Push::Sender.new(Current.user).deliver(
      ::Outsider::Push.payload(kind: 'chatwoot', title: "#{Current.user.name} · Teste", body: 'Assim chegam os avisos do Chatwoot.',
                               url: "#{::Outsider::Push.site}/app/accounts/#{Current.account.id}/settings/outsider/notifications",
                               tag: "test-#{Time.current.to_i}", test: true, origin: 'Teste',
                               **::Outsider::Push::Face.of(Current.user, Current.account))
    )
    render json: { sent: sent }
  end

  def remind
    person = Current.account.users.find(params[:user_id])
    ::Outsider::PushSetting.for(person, Current.account).update!(reminded_at: Time.current)
    head :no_content
  end

  # a ativação falhou neste aparelho: em que passo e o erro do navegador
  def problem
    problems.record(Current.user, step: params[:step].to_s.first(20), detail: params[:detail].to_s.first(200),
                                  label: params[:label].to_s.first(60))
    head :no_content
  end

  # daqui a alguns segundos chega um aviso de ligação de mentira em todos os aparelhos da pessoa
  def call_test
    return render json: { error: 'no_devices' }, status: :unprocessable_entity unless Current.user.notification_subscriptions.browser_push.exists?

    render json: wake.start_test(user: Current.user, path: test_path)
  end

  def call_test_status
    data = wake.log.find(params[:id], "teste-#{Current.user.id}")
    return head :not_found unless data

    render json: data.slice('at', 'sent_at', 'devices', 'received_at', 'action', 'action_at')
  end

  def wake_log
    entries = wake.log.recent(30)
    names = Current.account.users.where(id: entries.pluck('user_id')).pluck(:id, :name).to_h
    render json: entries.map { |entry| entry.merge('name' => names[entry['user_id']]) }
  end

  private

  def problems
    @problems ||= ::Outsider::Push::Problem.new(Current.account)
  end

  # o nome do aparelho ("Chrome · Android"); a ativação que tinha falhado sai da lista do administrador
  def remember_device(endpoint)
    key = ::Outsider::PushSetting.device_key(endpoint)
    devices = (setting.devices || {}).merge(key => { 'label' => params[:label].to_s.first(60).presence || 'Navegador',
                                                     'at' => Time.current.iso8601 })
    setting.update!(devices: devices, permission: 'granted')
    problems.clear(Current.user)
  end

  def wake
    ::Outsider::Voice::Wake.new(::Outsider::Voice::Settings.new(Current.account))
  end

  # a tela de onde a pessoa testou (abre ao tocar no aviso); outra coisa vira Minhas notificações
  def test_path
    path = params[:path].to_s
    prefix = "/app/accounts/#{Current.account.id}/"
    path.start_with?(prefix) && path.match?(%r{\A[\w/\-]+\z}) ? path : "#{prefix}settings/outsider/notifications"
  end

  def setting
    @setting ||= ::Outsider::PushSetting.for(Current.user, Current.account)
  end

  def administrator?
    Current.account_user&.administrator?
  end

  def check_administrator
    render json: { error: 'forbidden' }, status: :forbidden unless administrator?
  end

  def payload
    {
      enabled: ::Outsider::Push.enabled?, vapid: VapidService.public_key.present?, prefs: setting.merged_prefs,
      permission: setting.permission, reminded_at: setting.reminded_at&.iso8601, devices: devices, admin: administrator?,
      team: administrator? ? team : [], voice: voice?, problem: problems.all[Current.user.id]
    }
  end

  # a pessoa tem ramal ligado na Telefonia: aparece "Ligação perdida"
  def voice?
    settings = ::Outsider::Voice::Settings.new(Current.account)
    settings.enabled? && settings.agent_for(Current.user.id).present?
  end

  def devices
    labels = setting.devices || {}
    Current.user.notification_subscriptions.browser_push.order(:created_at).map do |subscription|
      endpoint = subscription.subscription_attributes['endpoint'].to_s
      info = labels[::Outsider::PushSetting.device_key(endpoint)] || {}
      { id: subscription.id, label: info['label'] || 'Navegador', activated_at: info['at'] || subscription.created_at.iso8601,
        tail: endpoint.last(24) }
    end
  end

  def team
    users = Current.account.users.order(:name).to_a
    counts = NotificationSubscription.browser_push.where(user_id: users.map(&:id)).group(:user_id).count
    settings = ::Outsider::PushSetting.where(account_id: Current.account.id, user_id: users.map(&:id)).index_by(&:user_id)
    failures = problems.all
    users.map { |user| team_row(user, counts[user.id].to_i, settings[user.id], failures[user.id]) }
  end

  def team_row(user, count, setting, failure)
    { id: user.id, name: user.name, devices: count, status: team_status(count, setting&.permission, failure),
      reminded_at: setting&.reminded_at&.iso8601, problem: count.zero? ? failure : nil }
  end

  # failed: tentou ativar e o aparelho não deixou (o motivo vem junto)
  def team_status(count, permission, failure)
    return 'active' if count.positive?
    return 'blocked' if permission == 'denied'

    failure ? 'failed' : 'never'
  end
end
