# OUTSIDER: manda um aviso para todos os navegadores (computador e celular) em que a pessoa ativou o push. Usa as mesmas
# chaves VAPID e a mesma tabela de aparelhos do Chatwoot (notification_subscriptions); aparelho vencido é apagado.
# OUTSIDER (push no celular): report devolve o que o serviço de push respondeu para cada aparelho (aviso de ligação).
# OUTSIDER (app Android): aparelho com endpoint "fcm:<token>" é o app Somos Chat e recebe pelo Firebase (Outsider::Push::Fcm).
class Outsider::Push::Sender
  def initialize(user)
    @user = user
  end

  def subscriptions
    @user.notification_subscriptions.browser_push
  end

  # ttl: por quanto tempo o serviço de push guarda o aviso para um aparelho desligado (a ligação tocando: segundos)
  def deliver(payload, ttl: 6.hours.to_i)
    report(payload, ttl: ttl).count { |result| result[:ok] }
  end

  # um resultado por aparelho: { endpoint:, ok:, error: } (error: "Unauthorized", "Timeout"...; o aparelho vencido some)
  def report(payload, ttl: 6.hours.to_i)
    message = JSON.generate(payload)
    subscriptions.filter_map do |subscription|
      endpoint = subscription.subscription_attributes['endpoint'].to_s
      if Outsider::Push::Fcm.endpoint?(endpoint)
        send_to_app(subscription, endpoint, message, ttl)
      elsif VapidService.public_key
        send_to(subscription, message, ttl)
      end
    end
  end

  private

  def send_to_app(subscription, endpoint, message, ttl)
    result = Outsider::Push::Fcm.deliver(subscription.subscription_attributes['fcm_token'], message, ttl)
    subscription.destroy! if result[:removed]
    result.merge(endpoint: endpoint)
  rescue StandardError => e
    Rails.logger.warn("[outsider push] app #{@user.id}: #{e.class} #{e.message}")
    { endpoint: endpoint, ok: false, error: "#{e.class.name.demodulize}: #{e.message.to_s.first(120)}" }
  end

  def send_to(subscription, message, ttl)
    attributes = subscription.subscription_attributes
    endpoint = attributes['endpoint'].to_s
    WebPush.payload_send(
      message: message, endpoint: endpoint, p256dh: attributes['p256dh'], auth: attributes['auth'],
      ttl: ttl, urgency: 'high', vapid: vapid, ssl_timeout: 5, open_timeout: 5, read_timeout: 5
    )
    { endpoint: endpoint, ok: true }
  rescue WebPush::ExpiredSubscription, WebPush::InvalidSubscription, WebPush::Unauthorized => e
    subscription.destroy!
    { endpoint: endpoint.to_s, ok: false, error: e.class.name.demodulize, removed: true }
  rescue StandardError => e
    Rails.logger.warn("[outsider push] #{@user.id}: #{e.class} #{e.message}")
    { endpoint: endpoint.to_s, ok: false, error: "#{e.class.name.demodulize}: #{e.message.to_s.first(120)}" }
  end

  def vapid
    { subject: Outsider::Push.site.presence || 'mailto:suporte@localhost', public_key: VapidService.public_key,
      private_key: VapidService.private_key }
  end
end
