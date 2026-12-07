Rails.application.routes.draw do
  namespace :api do
    namespace :v1 do
      get "health", to: "health#show"
      get "event_types", to: "event_types#index"

      resources :applications, only: %i[index show create update] do
        member do
          post :archive
          post :restore
        end
      end

      resources :endpoints, only: %i[create show index update] do
        member do
          post :rotate_secret
        end

        resources :event_subscriptions, only: %i[create destroy]
      end
    end
  end
end
