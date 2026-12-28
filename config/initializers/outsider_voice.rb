# OUTSIDER: telefonia (Entrega 22). Rotas do telefone no navegador, das telas do CRM e da central (Asterisk),
# que entra só com o token OUTSIDER_VOICE_TOKEN (ver app/controllers/outsider/voice_central_controller.rb).
# rubocop:disable Metrics/BlockLength
Rails.application.routes.prepend do
  namespace :api, defaults: { format: 'json' } do
    namespace :v1 do
      resources :accounts, only: [] do
        scope module: :accounts do
          namespace :outsider do
            resource :voice, only: [], controller: 'voice' do
              get :me
              get :lookup
              get :team
              post :recording
              # Entrega 26: ligação em andamento (contato e negócio) e avisos do sussurro
              patch :call, action: :update_call
              post :signal
              # técnicos: ligações da própria pessoa (aba Recentes do telefone)
              get :recent
              # app Somos Chat: histórico de ligações (consultor: as dele; administrador: todas, com filtro)
              get :history
              # push com o app fechado: o telefone está na frente ou no fundo
              post :front
            end
            # app Somos Chat: favoritos do telefone, guardados por pessoa
            resources :phone_favorites, only: [:index, :create] do
              delete :remove, on: :collection
            end
            namespace :crm do
              resource :voice_settings, only: [:show, :update]
              resource :call_goals, only: [:show, :update]
              resources :calls, only: [:index] do
                collection do
                  get :wallboard
                  get :export
                end
                delete :recording, on: :member, action: :destroy_recording
                patch :link, on: :member
              end
              # Entrega 26: URA (Telefonia > URA)
              resources :ivr_flows, only: [:index, :show, :create, :update, :destroy] do
                post :audios, on: :member
                # OUTSIDER (voz da URA): prévia da voz Piper
                post :voice_preview, on: :collection
                get :voice_preview, on: :collection, action: :voice_preview_audio
              end
              # Entrega 26: aba Ligações do negócio
              resources :opportunities, only: [] do
                resources :calls, controller: 'opportunity_calls', only: [:index]
              end
              resources :call_recordings, only: [:index] do
                member do
                  get :forward, action: :forward_options
                  post :forward
                end
              end
            end
          end
        end
      end
    end
  end

  scope 'outsider/voice/central/:account_id', controller: 'outsider/voice_central', as: 'outsider_voice_central' do
    get :pjsip
    get :extensions
    post :inbound
    post :outbound
    post :internal
    post :answered
    post :hangup
    post :status
    # Entrega 26: URA e monitoria
    post :ivr
    post :ivr_missing
    get :prompts
    get :prompt
    post :voicemail
    post :monitor
    # técnicos: acordar o celular (push de ligação) e o que a pessoa fez no aviso
    post :wake
    post :wake_status
    # OUTSIDER (voz da URA): prévia da voz Piper
    get :preview_job
    post :preview_audio
  end

  # técnicos: Atender e Recusar no aviso de ligação, com o Chatwoot fechado (token assinado, sem a sessão da pessoa)
  post 'outsider/push/call', to: 'outsider/push_call#create'
end
# rubocop:enable Metrics/BlockLength

# OUTSIDER: gravações de ligação vencidas (Entrega 25), uma vez por dia de madrugada. Job criado um a um (create),
# nunca com load_from_hash!, que apaga os agendamentos do schedule.yml que não estiverem no hash.
Rails.application.reloader.to_prepare do
  if Sidekiq.server?
    Sidekiq::Cron::Job.create(name: 'outsider_voice_recording_cleanup_job', cron: '40 4 * * *',
                              class: 'Outsider::Voice::RecordingCleanupJob', queue: 'scheduled_jobs')
  end
end
