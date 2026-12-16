Rails.application.routes.draw do
  namespace :api do
    namespace :v4 do
      resources :endpoints, only: :index
      resources :events, only: :index
    end
    namespace :v3 do
      resources :deliveries, only: %i[index show] do
        resources :attempts, only: %i[index show], controller: :delivery_attempts
        resources :replays, only: :index, controller: :delivery_replay_history
      end
      resources :delivery_replays, only: :create do
        post :preview, on: :collection
      end
      resources :failed_deliveries, only: :index
      get "delivery_metrics", to: "delivery_metrics#index"
      get "delivery_metrics/endpoints", to: "delivery_metrics#endpoints"
    end

    namespace :v2 do
      resources :deliveries, only: %i[index show]
    end

    namespace :v1 do
      get "health", to: "health#show"
      get "readiness", to: "readiness#show"
      namespace :operator do
        get "csrf", to: "/api/v1/operator_sessions#csrf"
        resource :session, only: %i[create show destroy], controller: "/api/v1/operator_sessions" do
          patch :workspace, on: :member
        end
      end
      get "event_types", to: "event_types#index"

      post "events", to: "event_ingestion#create"
      resources :events, only: %i[index show]
      resources :deliveries, only: %i[index show]

      resources :applications, only: %i[index show create update] do
        resource :retry_policy, only: %i[show update]
        member do
          post :archive
          post :restore
        end

        resources :api_keys, only: %i[create index destroy], controller: "application_api_keys"
        resources :events, only: %i[create], controller: "applications/events"
      end

      resources :endpoints, only: %i[create show index update] do
        resource :retry_policy, only: %i[show update]
        member do
          post :rotate_secret
        end

        resources :event_subscriptions, only: %i[create destroy]
      end
    end
  end
end
