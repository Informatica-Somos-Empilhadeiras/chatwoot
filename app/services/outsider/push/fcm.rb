# OUTSIDER (app Android Somos Chat): aviso pelo Firebase (FCM) para o app instalado no celular. O app se registra como um
# aparelho a mais da pessoa (notification_subscriptions do tipo browser_push, endpoint "fcm:<token>"), então tudo que
# já manda aviso para o navegador (mensagens, ligação chegando, ligação perdida) chega também no app, com o mesmo
# conteúdo no campo "p". Usa o projeto do Firebase configurado no Super Admin (FIREBASE_PROJECT_ID e
# FIREBASE_CREDENTIALS, o JSON da conta de serviço), o mesmo lugar que o Chatwoot usa para o app dele.
module Outsider::Push::Fcm
  PREFIX = 'fcm:'.freeze
  # o token do aparelho sumiu (app desinstalado ou dados apagados): o aparelho sai da lista
  GONE = %w[UNREGISTERED NOT_FOUND].freeze

  module_function

  def endpoint?(endpoint)
    endpoint.to_s.start_with?(PREFIX)
  end

  def configured?
    project_id.present? && credentials.present?
  end

  def project_id
    GlobalConfigService.load('FIREBASE_PROJECT_ID', nil)
  end

  def credentials
    GlobalConfigService.load('FIREBASE_CREDENTIALS', nil)
  end

  # o mesmo cliente do push do Chatwoot (gem fcm), com o token de acesso guardado até vencer
  def client
    @service = nil if @service_key != [project_id, credentials]
    @service_key = [project_id, credentials]
    @service ||= Notification::FcmService.new(project_id, credentials)
    @service.fcm_client
  end

  # { ok:, error:, removed: } como o Outsider::Push::Sender espera
  def deliver(token, message, ttl)
    deliver_data(token, { p: message }, ttl)
  end

  def deliver_data(token, data, ttl)
    return { ok: false, error: 'Firebase não configurado' } unless configured?

    response = client.send_v1(token: token, data: data, android: { priority: 'high', ttl: "#{ttl.to_i}s" })
    status = response[:status_code].to_i
    return { ok: true } if status == 200

    code = error_code(response[:body])
    { ok: false, error: "FCM #{status} #{code}".strip, removed: GONE.include?(code) }
  end

  def error_code(body)
    details = JSON.parse(body.to_s).dig('error', 'details') || []
    details.filter_map { |detail| detail['errorCode'] }.first || JSON.parse(body.to_s).dig('error', 'status')
  rescue JSON::ParserError
    nil
  end
end
