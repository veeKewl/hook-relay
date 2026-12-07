Rails.application.routes.draw do
  namespace :api do
    namespace :v2 do
      resources :deliveries, only: %i[index show]
    end

    namespace :v1 do
      get "health", to: "health#show"
      get "event_types", to: "event_types#index"

      post "events", to: "event_ingestion#create"
      resources :events, only: %i[index show]
      resources :deliveries, only: %i[index show]

      resources :applications, only: %i[index show create update] do
        member do
          post :archive
          post :restore
        end

        resources :api_keys, only: %i[create index destroy], controller: "application_api_keys"
        resources :events, only: %i[create], controller: "applications/events"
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
