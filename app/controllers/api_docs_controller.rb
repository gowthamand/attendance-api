class ApiDocsController < ActionController::API
  def show
    render body: swagger_ui_html, content_type: "text/html"
  end

  def openapi
    render json: self.class.openapi_spec
  end

  def favicon
    render body: self.class.favicon_svg, content_type: "image/svg+xml"
  end

  def webmanifest
    render json: {
      name: "Attendance API",
      short_name: "Attendance",
      icons: [
        {
          src: "/favicon.svg",
          sizes: "any",
          type: "image/svg+xml",
          purpose: "any maskable"
        }
      ],
      theme_color: "#2563eb",
      background_color: "#f6f8fa",
      display: "standalone"
    }
  end

  def self.openapi_spec
    {
      openapi: "3.0.3",
      info: {
        title: "Attendance API",
        version: "1.0.0",
        description: "Rails API backend for employee attendance, portal punch-in/out, leave, payroll, payslips, roles, permissions, and users."
      },
      servers: [
        { url: "/", description: "Current deployment" }
      ],
      tags: [
        { name: "System" },
        { name: "Authentication" },
        { name: "Portal" },
        { name: "Employees" },
        { name: "Users" },
        { name: "Roles" },
        { name: "Permissions" },
        { name: "Leave Requests" },
        { name: "Attendance Records" },
        { name: "Payrolls" }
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
              employee_id: { type: "integer", nullable: true },
              role: { "$ref": "#/components/schemas/Role" },
              employee: { "$ref": "#/components/schemas/Employee" },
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
              notes: { type: "string" },
              employee: { "$ref": "#/components/schemas/Employee" },
              hours_worked: { type: "number", format: "float", nullable: true }
            }
          },
          PortalAttendanceToday: {
            type: "object",
            properties: {
              employee: { "$ref": "#/components/schemas/Employee" },
              work_date: { type: "string", format: "date" },
              attendance_record: { "$ref": "#/components/schemas/AttendanceRecord" },
              can_punch_in: { type: "boolean" },
              can_punch_out: { type: "boolean" }
            }
          },
          AttendancePunchRequest: {
            type: "object",
            properties: {
              punch_type: { type: "string", enum: ["in", "out"], description: "Optional. Omit to auto punch in first, then punch out." },
              notes: { type: "string" }
            }
          },
          AttendancePunchResponse: {
            allOf: [
              { "$ref": "#/components/schemas/AttendanceRecord" },
              {
                type: "object",
                properties: {
                  punch_type: { type: "string", enum: ["in", "out"] },
                  punched_at: { type: "string", format: "date-time" }
                }
              }
            ]
          },
          Payroll: {
            type: "object",
            properties: {
              id: { type: "integer" },
              employee_id: { type: "integer" },
              employee: { "$ref": "#/components/schemas/Employee" },
              pay_period_start: { type: "string", format: "date" },
              pay_period_end: { type: "string", format: "date" },
              pay_date: { type: "string", format: "date" },
              currency: { type: "string", example: "INR" },
              payment_method: { type: "string", enum: ["bank_transfer", "cash", "check", "upi", "card", "other"] },
              payment_status: { type: "string", enum: ["draft", "pending", "paid", "failed", "cancelled"] },
              transaction_reference: { type: "string" },
              bank_name: { type: "string" },
              bank_account_last4: { type: "string", example: "1234" },
              basic_salary: { type: "number", format: "float" },
              allowances: { type: "number", format: "float" },
              bonuses: { type: "number", format: "float" },
              overtime_hours: { type: "number", format: "float" },
              overtime_rate: { type: "number", format: "float" },
              overtime_pay: { type: "number", format: "float" },
              gross_pay: { type: "number", format: "float" },
              tax_deduction: { type: "number", format: "float" },
              provident_fund: { type: "number", format: "float" },
              insurance_deduction: { type: "number", format: "float" },
              other_deductions: { type: "number", format: "float" },
              total_deductions: { type: "number", format: "float" },
              net_pay: { type: "number", format: "float" },
              payslip_number: { type: "string" },
              payslip_status: { type: "string", enum: ["not_generated", "generated", "sent", "downloaded"] },
              payslip_generated_at: { type: "string", format: "date-time" },
              payslip_url: { type: "string" },
              notes: { type: "string" }
            }
          },
          Payslip: {
            type: "object",
            properties: {
              payslip_number: { type: "string" },
              payslip_status: { type: "string" },
              payslip_generated_at: { type: "string", format: "date-time" },
              payslip_url: { type: "string" },
              employee: { "$ref": "#/components/schemas/Employee" },
              pay_period: { type: "object" },
              payment: { type: "object" },
              earnings: { type: "object" },
              deductions: { type: "object" },
              net_pay: { type: "number", format: "float" },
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
        "/api/v1/portal/attendance/today": {
          get: {
            tags: ["Portal"],
            summary: "Get current employee's attendance for today",
            security: [{ bearerAuth: [] }],
            responses: {
              "200": { description: "Today's portal attendance state", content: { "application/json": { schema: { "$ref": "#/components/schemas/PortalAttendanceToday" } } } },
              "401": { description: "Authentication required", content: { "application/json": { schema: { "$ref": "#/components/schemas/Error" } } } },
              "404": { description: "Employee profile not found", content: { "application/json": { schema: { "$ref": "#/components/schemas/Error" } } } }
            }
          }
        },
        "/api/v1/portal/attendance/punch": {
          post: {
            tags: ["Portal"],
            summary: "Punch current employee attendance from portal",
            description: "First punch creates today's check-in. Next punch sets check-out for the same day.",
            security: [{ bearerAuth: [] }],
            requestBody: {
              required: false,
              content: {
                "application/json": {
                  schema: { "$ref": "#/components/schemas/AttendancePunchRequest" }
                }
              }
            },
            responses: {
              "200": { description: "Punch recorded", content: { "application/json": { schema: { "$ref": "#/components/schemas/AttendancePunchResponse" } } } },
              "401": { description: "Authentication required", content: { "application/json": { schema: { "$ref": "#/components/schemas/Error" } } } },
              "404": { description: "Employee profile not found", content: { "application/json": { schema: { "$ref": "#/components/schemas/Error" } } } },
              "422": { description: "Validation error", content: { "application/json": { schema: { "$ref": "#/components/schemas/Error" } } } }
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
        "/api/v1/payrolls": collection_path("Payrolls", "Payroll", [{ name: "employee_id", in: "query", required: false, schema: { type: "integer" } }, { name: "pay_period_start", in: "query", required: false, schema: { type: "string", format: "date" } }, { name: "pay_period_end", in: "query", required: false, schema: { type: "string", format: "date" } }, { name: "payment_status", in: "query", required: false, schema: { type: "string" } }, { name: "payslip_status", in: "query", required: false, schema: { type: "string" } }]),
        "/api/v1/payrolls/{id}": member_path("Payrolls", "Payroll"),
        "/api/v1/payrolls/{id}/payslip": {
          get: {
            tags: ["Payrolls"],
            summary: "Get payroll payslip details",
            security: [{ bearerAuth: [] }],
            parameters: [
              { name: "id", in: "path", required: true, schema: { type: "integer" } }
            ],
            responses: {
              "200": { description: "Payslip response", content: { "application/json": { schema: { "$ref": "#/components/schemas/Payslip" } } } },
              "401": { description: "Authentication required", content: { "application/json": { schema: { "$ref": "#/components/schemas/Error" } } } },
              "403": { description: "Admin access required", content: { "application/json": { schema: { "$ref": "#/components/schemas/Error" } } } },
              "404": { description: "Not found", content: { "application/json": { schema: { "$ref": "#/components/schemas/Error" } } } }
            }
          }
        },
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

  def self.favicon_svg
    <<~SVG
      <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">
        <defs>
          <linearGradient id="bg" x1="8" y1="4" x2="56" y2="60" gradientUnits="userSpaceOnUse">
            <stop stop-color="#2563eb"/>
            <stop offset="1" stop-color="#0f172a"/>
          </linearGradient>
        </defs>
        <rect width="64" height="64" rx="16" fill="url(#bg)"/>
        <rect x="12" y="15" width="40" height="35" rx="6" fill="#ffffff"/>
        <rect x="12" y="15" width="40" height="11" rx="6" fill="#60a5fa"/>
        <rect x="20" y="9" width="5" height="13" rx="2.5" fill="#bfdbfe"/>
        <rect x="39" y="9" width="5" height="13" rx="2.5" fill="#bfdbfe"/>
        <path d="M22 37l7 7 15-18" fill="none" stroke="#16a34a" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"/>
      </svg>
    SVG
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
          <link rel="icon" href="/favicon.svg" type="image/svg+xml">
          <link rel="shortcut icon" href="/favicon.ico">
          <link rel="apple-touch-icon" href="/apple-touch-icon.png">
          <link rel="manifest" href="/site.webmanifest">
          <meta name="theme-color" content="#2563eb">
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
