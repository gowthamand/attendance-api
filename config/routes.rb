Rails.application.routes.draw do
  get "up", to: proc { [200, { "Content-Type" => "application/json" }, ['{"status":"ok"}']] }

  namespace :api do
    namespace :v1 do
      post "login", to: "sessions#create"
      get "session", to: "sessions#show"
      delete "session", to: "sessions#destroy"
      resources :employees
      resources :users
      resources :roles
      resources :permissions
      resources :leave_requests
      resources :attendance_records do
        collection do
          get :summary
        end
      end
    end
  end
end
