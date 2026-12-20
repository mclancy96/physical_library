Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check
  get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker
  get "manifest" => "rails/pwa#manifest", as: :pwa_manifest

  resource :session, only: %i[new create destroy]
  resources :passwords, param: :token, only: %i[new create edit update]
  resource :setup, only: %i[new create]
  resource :registration, only: %i[new create]
  resource :account, only: %i[show update]

  root "home#show"

  resources :books do
    collection do
      get :scan
      post :lookup
      post :batch
    end
    resource :like, only: %i[create destroy]
    resource :read_status, only: %i[update]
    resources :borrowings, only: %i[create]
    resources :reservations, only: %i[create]
    resources :taggings, only: %i[create destroy]
    member do
      post :fetch_cover
      post :refresh
    end
  end
  resources :borrowings, only: %i[index] do
    member { patch :return }
  end
  resources :reservations, only: %i[destroy]
  resources :authors, only: %i[index show edit update]
  resources :genres, only: %i[index show]
  # Makes a record from a name typed into a dropdown ("Add …"), answering with its id.
  resources :lookups, only: :create
  resources :series, only: %i[index show new create edit update destroy] do
    post :merge, on: :member
    post :check_missing, on: :member
  end
  resources :series_entries, only: [] do
    member do
      post :wishlist
      post :dismiss
    end
  end
  resources :dewey_codes, only: %i[index show] do
    collection { get :children }
  end
  resources :members

  namespace :admin do
    resource :settings, only: %i[show update]
    resources :imports, only: %i[index new create show]
    resource :series_lookup, only: :create
    resource :series_gaps, only: :create
    resource :cover_refresh, only: :create
    resource :backup, only: :create
    resource :duplicates, only: %i[show create]
  end

  resource :audit, only: :show
  resource :pick, only: :show
  resources :tags, only: %i[index update destroy]
  resource :stats, only: :show
  resources :push_subscriptions, only: :create do
    collection do
      delete :destroy
      post :test
    end
  end
  resource :export, only: :show

  get "offline" => "offline#show"
  get "offline/catalog" => "offline#catalog"
  get "offline/token" => "offline#token"
  post "offline/sync" => "offline#sync"
end
