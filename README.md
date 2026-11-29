# Attendance API

Rails API backend for the Attendance App.

## Tech Stack

| Layer | Technology |
|---|---|
| Backend | Ruby on Rails 6.1 API |
| Runtime | Ruby 2.6.10, Puma |
| Data store | Upstash Redis REST |
| Deploy | Render Docker Web Service |

## Environment Variables

| Variable | Required | Purpose |
|---|---|---|
| `RAILS_ENV` | yes | Use `production` on Render |
| `FRONTEND_ORIGIN` | yes | Allowed frontend origin for CORS |
| `SECRET_KEY_BASE` | yes in production | Rails token signing secret |
| `UPSTASH_REDIS_REST_URL` | yes | Upstash Redis REST URL |
| `UPSTASH_REDIS_REST_TOKEN` | yes | Upstash Redis REST token |

Generate `SECRET_KEY_BASE` with:

```bash
openssl rand -hex 64
```

## Run Locally

```bash
cp .env.example .env
```

Set your Upstash values in `.env`, then run:

```bash
docker compose up --build
```

Health check:

```bash
http://localhost:3000/up
```

API base URL:

```bash
http://localhost:3000/api/v1
```

Demo logins:

```bash
admin@example.com / password123
anika.rao@example.com / password123
vikram.singh@example.com / password123
meera.iyer@example.com / password123
```

## API Documentation

Interactive Swagger API docs are available from the Rails app.

| Page | Local URL | Production URL |
|---|---|---|
| Swagger UI | `http://localhost:3000/` | `https://attendance-api-delta-nine.vercel.app/` |
| Swagger UI alias | `http://localhost:3000/docs` | `https://attendance-api-delta-nine.vercel.app/docs` |
| OpenAPI JSON | `http://localhost:3000/api-docs/openapi.json` | `https://attendance-api-delta-nine.vercel.app/api-docs/openapi.json` |
| Health check | `http://localhost:3000/up` | `https://attendance-api-delta-nine.vercel.app/up` |

The Swagger UI documents these endpoint groups:

| Group | Endpoints |
|---|---|
| System | `GET /up` |
| Authentication | `POST /api/v1/login`, `GET /api/v1/session`, `DELETE /api/v1/session` |
| Employee Portal | `GET /api/v1/portal/attendance/today`, `POST /api/v1/portal/attendance/punch` |
| Employees | `/api/v1/employees`, `/api/v1/employees/{id}` |
| Users | `/api/v1/users`, `/api/v1/users/{id}` |
| Roles | `/api/v1/roles`, `/api/v1/roles/{id}` |
| Permissions | `/api/v1/permissions`, `/api/v1/permissions/{id}` |
| Leave Requests | `/api/v1/leave_requests`, `/api/v1/leave_requests/{id}` |
| Attendance Records | `/api/v1/attendance_records`, `/api/v1/attendance_records/{id}`, `GET /api/v1/attendance_records/summary` |
| Payrolls | `/api/v1/payrolls`, `/api/v1/payrolls/{id}`, `GET /api/v1/payrolls/{id}/payslip` |

To test protected endpoints in Swagger UI:

1. Call `POST /api/v1/login` with the demo credentials.
2. Copy the returned `token`.
3. Click `Authorize` in Swagger UI.
4. Paste the token into the bearer auth field.

Employee portal attendance punch endpoints let a logged-in employee user check today's attendance state and punch in/out for the current day. The user must be linked to an employee through `employee_id` or by matching the employee email.

Payroll endpoints are admin-only and include payment details, salary components, deductions, payment status, and payslip metadata.

## Deploy to Render

1. Push this repo to GitHub.
2. In Render, create a new Blueprint from this repo.
3. Render will read `render.yaml` and create `attendance-api`.
4. Set these secret env vars in Render:

```text
SECRET_KEY_BASE=<openssl rand -hex 64 output>
UPSTASH_REDIS_REST_URL=<your-upstash-rest-url>
UPSTASH_REDIS_REST_TOKEN=<your-upstash-rest-token>
```

5. Deploy.
6. Test:

```text
https://<render-service-url>/up
```

Expected:

```json
{"status":"ok"}
```

## Connect Vercel Frontend

In the frontend Vercel project, set:

```text
RAILS_API_BASE_URL=https://<render-service-url>/api/v1
```

Redeploy Vercel after updating the env var.
