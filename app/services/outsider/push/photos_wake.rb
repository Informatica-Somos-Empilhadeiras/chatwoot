# OUTSIDER (fotos em lote): acorda o app Somos Chat (1.6 em diante) para terminar de mandar as fotos que ficaram no celular.
# É um aviso só para o app, sem nada na tela; o navegador e o app antigo não recebem ou ignoram.
class Outsider::Push::PhotosWake
  TTL = 1.hour.to_i

  def initialize(user)
    @user = user
  end

  # quantos aparelhos receberam
  def perform
    return 0 unless Outsider::Push.enabled? && Outsider::Push::Fcm.configured?

    tokens.count { |token| Outsider::Push::Fcm.deliver_data(token, { wake: 'photos' }, TTL)[:ok] }
  rescue StandardError => e
    Rails.logger.warn("[outsider push] photos wake #{@user.id}: #{e.class} #{e.message}")
    0
  end

  private

  def tokens
    @user.notification_subscriptions.browser_push.filter_map { |subscription| subscription.subscription_attributes['fcm_token'].presence }
  end
end
