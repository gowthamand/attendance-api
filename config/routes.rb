Rails.application.routes.draw do
  api_details = proc do
    body = {
      name: "Attendance API",
      version: "v1",
      status: "ok",
      health: "/up",
      base_url: "/api/v1",
      authentication: {
        login: "POST /api/v1/login",
        current_session: "GET /api/v1/session",
        logout: "DELETE /api/v1/session"
      },
      resources: {
        employees: "/api/v1/employees",
        users: "/api/v1/users",
        roles: "/api/v1/roles",
        permissions: "/api/v1/permissions",
        leave_requests: "/api/v1/leave_requests",
        attendance_records: "/api/v1/attendance_records",
        attendance_summary: "GET /api/v1/attendance_records/summary"
      },
      demo_login: {
        email: "admin@example.com",
        password: "password123"
      }
    }.to_json

    [200, { "Content-Type" => "application/json" }, [body]]
  end

  root to: api_details
  get "up", to: proc { [200, { "Content-Type" => "application/json" }, ['{"status":"ok"}']] }

  namespace :api do
    namespace :v1 do
      root to: api_details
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
