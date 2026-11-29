# OUTSIDER: Novidades (anúncios para a equipe e passo a passo com foco). Ver app/services/outsider/announcements.rb.
Rails.application.routes.prepend do
  namespace :api, defaults: { format: 'json' } do
    namespace :v1 do
      resources :accounts, only: [] do
        scope module: :accounts do
          namespace :outsider do
            resources :announcements, only: [:index, :show, :create, :update, :destroy] do
              get :profiles, on: :collection
              member do
                post :seen
                post :reset
              end
            end
          end
        end
      end
    end
  end
end
