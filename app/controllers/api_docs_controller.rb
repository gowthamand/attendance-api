class ApiDocsController < ActionController::API
  def show
    render body: swagger_ui_html, content_type: "text/html"
  end

  def openapi
    render json: self.class.openapi_spec
  end

  def self.openapi_spec
    {
      openapi: "3.0.3",
      info: {
        title: "Attendance API",
        version: "1.0.0",
        description: "Rails API backend for employee attendance, leave, roles, permissions, and users."
      },
      servers: [
        { url: "/", description: "Current deployment" }
      ],
      tags: [
        { name: "System" },
        { name: "Authentication" },
        { name: "Employees" },
        { name: "Users" },
        { name: "Roles" },
        { name: "Permissions" },
        { name: "Leave Requests" },
        { name: "Attendance Records" }
      ],
      components: {
        securitySchemes: {
          bearerAuth: {
            type: "http",
            scheme: "bearer",
            bearerFormat: "Session token"
          }
        },
        schemas: {
          Error: {
            type: "object",
            properties: {
              error: { type: "string" },
              errors: { type: "array", items: { type: "string" } }
            }
          },
          LoginRequest: {
            type: "object",
            required: ["email", "password"],
            properties: {
              email: { type: "string", example: "admin@example.com" },
              password: { type: "string", example: "password123" }
            }
          },
          LoginResponse: {
            type: "object",
            properties: {
              token: { type: "string" },
              expires_at: { type: "string", format: "date-time" },
              user: { "$ref": "#/components/schemas/User" }
            }
          },
          Employee: {
            type: "object",
            properties: {
              id: { type: "integer" },
              first_name: { type: "string" },
              last_name: { type: "string" },
              email: { type: "string" },
              department: { type: "string" },
              position: { type: "string" },
              active: { type: "boolean" },
              created_at: { type: "string", format: "date-time" },
              updated_at: { type: "string", format: "date-time" }
            }
          },
          User: {
            type: "object",
            properties: {
              id: { type: "integer" },
              first_name: { type: "string" },
              last_name: { type: "string" },
              email: { type: "string" },
              phone: { type: "string" },
              role_id: { type: "integer" },
              role: { "$ref": "#/components/schemas/Role" },
              active: { type: "boolean" },
              created_at: { type: "string", format: "date-time" },
              updated_at: { type: "string", format: "date-time" }
            }
          },
          Role: {
            type: "object",
            properties: {
              id: { type: "integer" },
              name: { type: "string" },
              description: { type: "string" },
              active: { type: "boolean" },
              permission_ids: { type: "array", items: { type: "integer" } },
              permissions: { type: "array", items: { "$ref": "#/components/schemas/Permission" } }
            }
          },
          Permission: {
            type: "object",
            properties: {
              id: { type: "integer" },
              name: { type: "string" },
              resource: { type: "string" },
              action: { type: "string" },
              description: { type: "string" }
            }
          },
          LeaveRequest: {
            type: "object",
            properties: {
              id: { type: "integer" },
              user_id: { type: "integer" },
              start_date: { type: "string", format: "date" },
              end_date: { type: "string", format: "date" },
              leave_type: { type: "string" },
              reason: { type: "string" },
              status: { type: "string", enum: ["pending", "approved", "rejected", "cancelled"] }
            }
          },
          AttendanceRecord: {
            type: "object",
            properties: {
              id: { type: "integer" },
              employee_id: { type: "integer" },
              work_date: { type: "string", format: "date" },
              check_in: { type: "string" },
              check_out: { type: "string" },
              status: { type: "string", enum: ["present", "absent", "late", "on_leave"] },
              notes: { type: "string" }
            }
          }
        }
      },
      paths: {
        "/up": {
          get: {
            tags: ["System"],
            summary: "Health check",
            responses: {
              "200": {
                description: "Application is healthy",
                content: {
                  "application/json": {
                    example: { status: "ok" }
                  }
                }
              }
            }
          }
        },
        "/api/v1/login": {
          post: {
            tags: ["Authentication"],
            summary: "Create a session token",
            requestBody: {
              required: true,
              content: {
                "application/json": {
                  schema: { "$ref": "#/components/schemas/LoginRequest" }
                }
              }
            },
            responses: {
              "200": { description: "Authenticated", content: { "application/json": { schema: { "$ref": "#/components/schemas/LoginResponse" } } } },
              "401": { description: "Invalid credentials", content: { "application/json": { schema: { "$ref": "#/components/schemas/Error" } } } }
            }
          }
        },
        "/api/v1/session": {
          get: {
            tags: ["Authentication"],
            summary: "Get the current session user",
            security: [{ bearerAuth: [] }],
            responses: {
              "200": { description: "Current user", content: { "application/json": { schema: { "$ref": "#/components/schemas/User" } } } },
              "401": { description: "Authentication required", content: { "application/json": { schema: { "$ref": "#/components/schemas/Error" } } } }
            }
          },
          delete: {
            tags: ["Authentication"],
            summary: "Destroy the current session",
            security: [{ bearerAuth: [] }],
            responses: {
              "204": { description: "Session destroyed" }
            }
          }
        },
        "/api/v1/employees": collection_path("Employees", "Employee"),
        "/api/v1/employees/{id}": member_path("Employees", "Employee"),
        "/api/v1/users": collection_path("Users", "User"),
        "/api/v1/users/{id}": member_path("Users", "User"),
        "/api/v1/roles": collection_path("Roles", "Role"),
        "/api/v1/roles/{id}": member_path("Roles", "Role"),
        "/api/v1/permissions": collection_path("Permissions", "Permission"),
        "/api/v1/permissions/{id}": member_path("Permissions", "Permission"),
        "/api/v1/leave_requests": collection_path("Leave Requests", "LeaveRequest"),
        "/api/v1/leave_requests/{id}": member_path("Leave Requests", "LeaveRequest"),
        "/api/v1/attendance_records": collection_path("Attendance Records", "AttendanceRecord", [{ name: "employee_id", in: "query", required: false, schema: { type: "integer" } }, { name: "work_date", in: "query", required: false, schema: { type: "string", format: "date" } }]),
        "/api/v1/attendance_records/{id}": member_path("Attendance Records", "AttendanceRecord"),
        "/api/v1/attendance_records/summary": {
          get: {
            tags: ["Attendance Records"],
            summary: "Get attendance summary",
            security: [{ bearerAuth: [] }],
            parameters: [
              { name: "work_date", in: "query", required: false, schema: { type: "string", format: "date" } }
            ],
            responses: {
              "200": { description: "Attendance summary" },
              "401": { description: "Authentication required", content: { "application/json": { schema: { "$ref": "#/components/schemas/Error" } } } }
            }
          }
        }
      }
    }
  end

  def self.collection_path(tag, schema_name, parameters = [])
    {
      get: {
        tags: [tag],
        summary: "List #{tag.downcase}",
        security: [{ bearerAuth: [] }],
        parameters: parameters,
        responses: {
          "200": { description: "List response", content: { "application/json": { schema: { type: "array", items: { "$ref": "#/components/schemas/#{schema_name}" } } } } },
          "401": { description: "Authentication required", content: { "application/json": { schema: { "$ref": "#/components/schemas/Error" } } } }
        }
      },
      post: {
        tags: [tag],
        summary: "Create #{tag.downcase.singularize}",
        security: [{ bearerAuth: [] }],
        requestBody: {
          required: true,
          content: {
            "application/json": {
              schema: {
                type: "object",
                properties: {
                  tag.downcase.tr(" ", "_").singularize => { "$ref": "#/components/schemas/#{schema_name}" }
                }
              }
            }
          }
        },
        responses: {
          "201": { description: "Created", content: { "application/json": { schema: { "$ref": "#/components/schemas/#{schema_name}" } } } },
          "401": { description: "Authentication required", content: { "application/json": { schema: { "$ref": "#/components/schemas/Error" } } } },
          "422": { description: "Validation error", content: { "application/json": { schema: { "$ref": "#/components/schemas/Error" } } } }
        }
      }
    }
  end

  def self.member_path(tag, schema_name)
    id_parameter = { name: "id", in: "path", required: true, schema: { type: "integer" } }

    {
      get: {
        tags: [tag],
        summary: "Get #{tag.downcase.singularize}",
        security: [{ bearerAuth: [] }],
        parameters: [id_parameter],
        responses: {
          "200": { description: "Resource response", content: { "application/json": { schema: { "$ref": "#/components/schemas/#{schema_name}" } } } },
          "401": { description: "Authentication required", content: { "application/json": { schema: { "$ref": "#/components/schemas/Error" } } } },
          "404": { description: "Not found", content: { "application/json": { schema: { "$ref": "#/components/schemas/Error" } } } }
        }
      },
      put: update_operation(tag, schema_name, id_parameter),
      patch: update_operation(tag, schema_name, id_parameter),
      delete: {
        tags: [tag],
        summary: "Delete #{tag.downcase.singularize}",
        security: [{ bearerAuth: [] }],
        parameters: [id_parameter],
        responses: {
          "204": { description: "Deleted" },
          "401": { description: "Authentication required", content: { "application/json": { schema: { "$ref": "#/components/schemas/Error" } } } },
          "404": { description: "Not found", content: { "application/json": { schema: { "$ref": "#/components/schemas/Error" } } } }
        }
      }
    }
  end

  def self.update_operation(tag, schema_name, id_parameter)
    {
      tags: [tag],
      summary: "Update #{tag.downcase.singularize}",
      security: [{ bearerAuth: [] }],
      parameters: [id_parameter],
      requestBody: {
        required: true,
        content: {
          "application/json": {
            schema: {
              type: "object",
              properties: {
                tag.downcase.tr(" ", "_").singularize => { "$ref": "#/components/schemas/#{schema_name}" }
              }
            }
          }
        }
      },
      responses: {
        "200": { description: "Updated", content: { "application/json": { schema: { "$ref": "#/components/schemas/#{schema_name}" } } } },
        "401": { description: "Authentication required", content: { "application/json": { schema: { "$ref": "#/components/schemas/Error" } } } },
        "404": { description: "Not found", content: { "application/json": { schema: { "$ref": "#/components/schemas/Error" } } } },
        "422": { description: "Validation error", content: { "application/json": { schema: { "$ref": "#/components/schemas/Error" } } } }
      }
    }
  end

  private

  def swagger_ui_html
    <<~HTML
      <!doctype html>
      <html lang="en">
        <head>
          <meta charset="utf-8">
          <meta name="viewport" content="width=device-width, initial-scale=1">
          <title>Attendance API Docs</title>
          <link rel="stylesheet" href="https://unpkg.com/swagger-ui-dist@5/swagger-ui.css">
          <style>
            body { margin: 0; background: #f6f8fa; }
            .swagger-ui .topbar { display: none; }
          </style>
        </head>
        <body>
          <div id="swagger-ui"></div>
          <script src="https://unpkg.com/swagger-ui-dist@5/swagger-ui-bundle.js"></script>
          <script src="https://unpkg.com/swagger-ui-dist@5/swagger-ui-standalone-preset.js"></script>
          <script>
            window.ui = SwaggerUIBundle({
              url: "/api-docs/openapi.json",
              dom_id: "#swagger-ui",
              deepLinking: true,
              persistAuthorization: true,
              presets: [
                SwaggerUIBundle.presets.apis,
                SwaggerUIStandalonePreset
              ],
              plugins: [
                SwaggerUIBundle.plugins.DownloadUrl
              ],
              layout: "StandaloneLayout"
            });
          </script>
        </body>
      </html>
    HTML
  end
end
