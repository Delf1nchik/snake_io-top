Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  namespace :api do
    namespace :v1 do
      post "auth/register", to: "registrations#create"
      post "auth/login", to: "sessions#create"
      delete "auth/logout", to: "sessions#destroy"
      get "profile", to: "profiles#show"
      post "game/start", to: "game#start"
      post "game/input", to: "game#input"
      get "game/state", to: "game#state"
      get "skins", to: "skins#index"
    end
  end
end
