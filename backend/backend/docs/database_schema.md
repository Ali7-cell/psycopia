# Psycopia (Care360) — Neon PostgreSQL Schema & System Design Guide

## 1. Database Engine & Hosting
- **Engine:** PostgreSQL 18 (Neon Serverless Postgres)
- **Project ID:** `proud-base-66595627` (`psycopia`, `aws-ap-southeast-1`)
- **Database Name:** `neondb`
- **Branches:**
  - `production` (`br-sweet-pine-biiikt9m`) — Live FastAPI Cloud production branch (`https://psycopia.fastapicloud.dev`)
  - `test` (`br-steep-dawn-bi84i169`) — Isolated branch for `pytest` automated integration tests
- **Driver & Pooling:** `psycopg[binary]==3.3.5` + `psycopg-pool==3.3.1` (`min_size=0`, `max_size=5`, `max_idle=60`, `check_connection` + automatic stale SSL retry) using Neon's `-pooler` endpoint with `sslmode=require`.

## 2. Relational Domain Division (10 Core Tables)
Migrations:
- [`migrations/001_initial_schema.sql`](../migrations/001_initial_schema.sql)
- [`migrations/002_production_enhancements.sql`](../migrations/002_production_enhancements.sql)

```text
users (id PK, email UNIQUE CI, password_hash, full_name, role, specialty, license_number, phone, is_active)
  ├──< refresh_tokens (id PK, token_hash UNIQUE, user_id FK -> users.id, expires_at, is_used, replaced_by_token_hash)
  ├──1 athletes (id PK, user_id UNIQUE FK -> users.id, assigned_therapist_id FK -> users.id, age, gender, sport, recovery_week, pain_severity, pain_locations, injury_notes, diet_plan, study_group, fcm_device_token)
  │      ├──< sensor_data (id PK, athlete_id FK -> athletes.id, gs, sc, sl, pa, ts, hr, emg, received_at)
  │      ├──< exercise_logs (id PK, athlete_id FK -> athletes.id, plan_title, exercises JSONB[{name,sets,reps,completed,...}], diet_notes, notes, prescribed_by_therapist, therapist_id, acknowledged_by_athlete, completed)
  │      ├──< pain_logs (id PK, athlete_id FK -> athletes.id, pain_level 0..10, location, notes, recorded_at)
  │      ├──< assessments (id PK, athlete_id FK -> athletes.id, therapist_id FK -> users.id, assessment_type, score, max_score, item_scores JSONB)
  │      └──< protocols (id PK, athlete_id FK -> athletes.id, therapist_id FK -> users.id, title, phase TEXT, exercises JSONB, frequency_per_week, duration_weeks, notes, is_active)
  │             └──< protocol_audit_log (id PK, protocol_id FK -> protocols.id, athlete_id FK -> athletes.id, changed_by_user_id FK -> users.id, previous_values JSONB, new_values JSONB)
  └──< invites (id PK, email, therapist_id FK -> users.id, token UNIQUE, status, expires_at)
```

## 3. Running Migrations
```bash
psql "$DATABASE_URL" -f backend/backend/migrations/001_initial_schema.sql
psql "$DATABASE_URL" -f backend/backend/migrations/002_production_enhancements.sql
```
Always validate migrations on the `test` branch before applying to `production`.
