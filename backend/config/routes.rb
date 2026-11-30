Rails.application.routes.draw do
  namespace :api do
    namespace :v1 do
      get "health", to: "health#show"

      resources :applications, only: %i[index show create update] do
        member do
          post :archive
          post :restore
        end
      end
    end
  end
end
