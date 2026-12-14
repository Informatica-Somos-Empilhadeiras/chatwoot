# OUTSIDER (Agenda e contatos): CRM > Agenda (tarefas + follow-ups do ERP + retornos + ligações perdidas), o "Registrar
# contato", os follow-ups do ERP (painel dos documentos e Reativar), Contatos > Pessoas e Empresas e o "Abrir conversa".
# Rotas novas pedem reiniciar o Rails.
Rails.application.routes.prepend do
  namespace :api, defaults: { format: 'json' } do
    namespace :v1 do
      resources :accounts, only: [] do
        scope module: :accounts do
          namespace :outsider do
            resources :people, only: [:index, :show]
            resources :contact_conversations, only: [:create]
            namespace :crm do
              resources :agenda, only: [:index]
              resources :contact_logs, only: [:index, :create]
            end
            namespace :erp do
              resources :followups, only: [:index] do
                get :reactivate, on: :collection
              end
              resources :client_sheets, only: [:index]
              get 'client_sheets/:company/:code', to: 'client_sheets#show', constraints: { company: /[a-z0-9_]+/, code: /\d+/ }
            end
          end
        end
      end
    end
  end
end
