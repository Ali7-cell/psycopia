# ACL Rehab App — Backend

Production-grade FastAPI + MongoDB backend for a Sensor-Based ACL Rehabilitation mobile app.

## Tech Stack

- **Python 3.11** / **FastAPI** (async)
- **MongoDB Atlas** via **Motor** (async driver)
- **JWT** authentication (`python-jose`) + **bcrypt** passwords (`passlib`)
- **Firebase Admin SDK** for push notifications (FCM)
- **APScheduler** for daily exercise reminders
- **Pydantic v2** for all request/response validation
- **reportlab** for PDF report generation

## Quick Start

### 1. Clone and install

```bash
cd backend
python -m venv venv
# Windows
venv\Scripts\activate
# macOS/Linux
source venv/bin/activate
pip install -r requirements.txt
```

### 2. Configure environment

```bash
cp .env.example .env
# Edit .env and fill in your values
```

**Required variables:**
- `MONGODB_URI` — MongoDB Atlas connection string
- `JWT_SECRET_KEY` — A strong random secret (e.g. `openssl rand -hex 32`)

**Optional:**
- `FIREBASE_SERVICE_ACCOUNT_JSON` — For push notifications (see FCM Setup below)

### 3. Run locally

```bash
uvicorn app.main:app --reload
```

API docs available at: `http://localhost:8000/docs`

Health check: `GET http://localhost:8000/api/v1/health`

### 4. Run tests

```bash
pytest tests/ -v --asyncio-mode=auto
```

## FCM Push Notifications Setup

1. Go to [Firebase Console](https://console.firebase.google.com)
2. Select your project → **Project Settings** → **Service Accounts**
3. Click **Generate new private key** → download the JSON file
4. Convert to a single-line string:
   ```bash
   cat service-account.json | python -c "import sys,json; print(json.dumps(json.load(sys.stdin)))"
   ```
5. Paste the single-line JSON into `FIREBASE_SERVICE_ACCOUNT_JSON` in your `.env`
6. Restart the app — you should see "Firebase Admin SDK initialised successfully" in logs

If `FIREBASE_SERVICE_ACCOUNT_JSON` is not set, the app still starts normally but push notifications are disabled (a warning is logged).

## API Endpoints

| Method | Path | Auth | Description |
|--------|------|------|-------------|
| POST | `/api/v1/auth/register` | None | Register a new user |
| POST | `/api/v1/auth/login` | None | Login (brute-force protected) |
| POST | `/api/v1/auth/refresh` | None | Rotate refresh token |
| POST | `/api/v1/auth/logout` | Bearer | Logout (delete refresh token) |
| GET | `/api/v1/health` | None | Health check (pings MongoDB) |
| POST | `/api/v1/athletes/` | Bearer | Create athlete profile |
| GET | `/api/v1/athletes/me` | Bearer | Get own athlete profile |
| POST | `/api/v1/sensors/upload` | Bearer | Upload sensor batch (rate-limited) |
| WS | `/api/v1/ws/sensor/{id}` | `?token=` | Real-time sensor stream |
| POST | `/api/v1/exercises/` | Bearer | Log exercise session |
| POST | `/api/v1/exercises/auto-generate` | Bearer | Auto-generate exercise plan |
| POST | `/api/v1/pain/` | Bearer | Record pain log (NPRS 0-10) |
| POST | `/api/v1/assessments/` | Bearer (therapist) | Record assessment |
| POST | `/api/v1/protocols/` | Bearer (therapist) | Create protocol |
| PUT | `/api/v1/protocols/{id}` | Bearer (therapist) | Update (audited) |
| GET | `/api/v1/therapist/patients` | Bearer (therapist) | Scoped patient list |
| GET | `/api/v1/therapist/patients/alerts` | Bearer (therapist) | Missed-session alerts |
| GET | `/api/v1/reports/sensor-csv/{id}` | Bearer | Streaming CSV export |
| GET | `/api/v1/reports/pdf/{id}` | Bearer | PDF report |
| PUT | `/api/v1/notifications/device-token` | Bearer | Register FCM token |

## Deployment (Railway)

1. Push to GitHub
2. Connect repo in [Railway](https://railway.app)
3. Set environment variables in Railway dashboard
4. Railway auto-detects the Dockerfile and deploys
5. Set the health check path to `/api/v1/health`

## Scaling Limitation — Single Instance Only

> ⚠️ **IMPORTANT**: The following features are **in-memory / single-process** and will break if Railway runs more than one instance or worker:

1. **Rate limiting** (sensor upload) — each instance has independent counters; an attacker could bypass limits by hitting different instances
2. **Login brute-force protection** — same issue as rate limiting
3. **APScheduler daily reminder job** — runs once per instance, causing duplicate push notifications

**This is acceptable for the FYP scope** (25 concurrent athletes, single Railway instance).

**At real scale, the fix would be:**
- Redis-backed rate limiter (e.g. `redis` + sliding window)
- Redis-backed distributed lock for the scheduler (or a single "leader" instance for cron jobs)
- Or an external scheduler service (e.g. Railway Cron, Cloud Scheduler)

## Known Limitations / What I'd Do Differently at Real Scale

1. **In-memory rate limiting** → Redis-backed (see above)
2. **APScheduler in-process** → Dedicated task queue (Celery, Cloud Tasks)
3. **No email verification** → Add email confirmation flow
4. **No pagination cursors** → Replace skip/limit with cursor-based pagination for large datasets
5. **WebSocket single-server** → Redis Pub/Sub for multi-server WS relay
6. **PDF generation synchronous** → Background job for large reports
7. **No API versioning middleware** → Proper version routing for future API changes
