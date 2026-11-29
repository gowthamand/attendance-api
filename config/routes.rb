Rails.application.routes.draw do
  root to: "api_docs#show"
  get "docs", to: "api_docs#show"
  get "api-docs", to: "api_docs#show"
  get "api-docs/openapi", to: "api_docs#openapi"
  get "api-docs/openapi.json", to: "api_docs#openapi"
  get "up", to: proc { [200, { "Content-Type" => "application/json" }, ['{"status":"ok"}']] }

  namespace :api do
    namespace :v1 do
      root to: redirect("/docs")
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
