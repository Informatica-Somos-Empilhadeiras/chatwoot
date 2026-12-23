# OUTSIDER: aviso novo no navegador e no celular (ver app/services/outsider/push.rb). Ouvinte das mensagens e avisos do
# Chatwoot, troca do push do navegador do Chatwoot pelo novo e as rotas da tela Configurações > Notificações.

# OUTSIDER (push no celular): o service worker (/sw.js e o /outsider-push-sw.js que ele importa) sai sem cache. Com o
# "guarde por 1 ano" que o Rails põe nos arquivos de public/, o Cloudflare e o navegador do celular seguiam entregando
# o aviso antigo depois do build, e o celular só troca o aviso quando estes dois arquivos vêm do servidor.
class OutsiderServiceWorkerNoCache
  PATHS = %w[/sw.js /outsider-push-sw.js].freeze

  def initialize(app)
    @app = app
  end

  def call(env)
    status, headers, body = @app.call(env)
    if PATHS.include?(env['PATH_INFO'])
      headers.delete('Cache-Control')
      headers['cache-control'] = 'no-cache'
    end
    [status, headers, body]
  end
end
Rails.application.config.middleware.insert_before 0, OutsiderServiceWorkerNoCache

Rails.application.config.to_prepare do
  unless Notification::PushNotificationService < Outsider::Push::ReplaceBrowserPush
    Notification::PushNotificationService.prepend(Outsider::Push::ReplaceBrowserPush)
  end

  # o event_handlers.rb roda antes deste arquivo e já registrou os ouvintes sem este: registra aqui
  async = Rails.configuration.try(:dispatcher)&.async_dispatcher
  # (pelo nome da classe: no dev, depois de recarregar o código, não registra de novo)
  if async
    listeners = async.send(:local_registrations).map { |registration| registration.listener.class.name }
    async.subscribe(Outsider::PushListener.instance) if listeners.exclude?('Outsider::PushListener')
  end
end

Rails.application.routes.prepend do
  namespace :api, defaults: { format: 'json' } do
    namespace :v1 do
      resources :accounts, only: [] do
        scope module: :accounts do
          namespace :outsider do
            get 'push', to: 'push#show'
            patch 'push', to: 'push#update'
            post 'push/devices', to: 'push#register'
            delete 'push/devices/:device_id', to: 'push#unregister'
            post 'push/permission', to: 'push#permission'
            post 'push/test', to: 'push#test'
            post 'push/remind/:user_id', to: 'push#remind'
            # OUTSIDER (push no celular): ativação que falhou, teste da ligação com o app fechado e o caminho dos avisos
            post 'push/problem', to: 'push#problem'
            post 'push/call_test', to: 'push#call_test'
            get 'push/call_test/:id', to: 'push#call_test_status'
            get 'push/wake_log', to: 'push#wake_log'
            # OUTSIDER (app Android): o app Somos Chat se registra para receber os avisos pelo Firebase
            post 'push/app_devices', to: 'push#register_app'
          end
        end
      end
    end
  end

  # "Marcar como lida" no próprio aviso (token assinado, sem a sessão da pessoa)
  post 'outsider/push/read', to: 'outsider/push_read#create'
  # "Envie uma resposta rápida" no próprio aviso
  post 'outsider/push/reply', to: 'outsider/push_reply#create'
  # OUTSIDER (app Android): o app saiu do Chatwoot; o token do Firebase (segredo do aparelho) basta para tirar o aparelho
  delete 'outsider/push/app_devices', to: 'outsider/push_app_devices#destroy'
end
