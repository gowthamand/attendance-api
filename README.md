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

Demo login:

```bash
admin@example.com / password123
```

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
