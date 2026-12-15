Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  namespace :api do
    namespace :v2 do
      post "game/start", to: "game#start"
      post "game/:room_id/input", to: "game#input"
      get "game/:room_id/state", to: "game#state"
      get "game/:room_id/result", to: "game#result"
      post "game/:room_id/leave", to: "game#leave"
    end

    namespace :v1 do
      post "auth/register", to: "registrations#create"
      post "auth/login", to: "sessions#create"
      delete "auth/logout", to: "sessions#destroy"
      get "profile", to: "profiles#show"
      get "leaderboard", to: "leaderboard#index"
      post "game/start", to: "game#start"
      post "game/input", to: "game#input"
      get "game/state", to: "game#state"
      resources :skins, only: :index, constraints: { id: /\d+/ } do
        post :purchase, on: :member
        post :equip, on: :member
      end
    end
  end
end
