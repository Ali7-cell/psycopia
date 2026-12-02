# Psycopia (Care360) — Neon PostgreSQL Schema & Operations Guide

## 1. Database Engine & Hosting
- **Engine:** PostgreSQL 17 (Neon Serverless Postgres)
- **Project ID:** `little-fire-27835270` (`psycopia-acl-rehab`, `aws-ap-southeast-1`)
- **Database Name:** `acl_rehab`
- **Branches:**
  - `main` (`br-dark-block-birw54z4`) — Primary production/development branch
  - `test` (`br-shy-cell-bixlfk07`) — Isolated branch for `pytest` automated tests
- **Driver & Pooling:** `psycopg[binary]==3.3.5` + `psycopg-pool==3.3.1` (`min_size=1`, `max_size=5`) using Neon's `-pooler` endpoint with `sslmode=require`.

## 2. Schema & Entity Relationships
Migration script: [`migrations/001_initial_schema.sql`](../migrations/001_initial_schema.sql)

```text
users (id PK, email UNIQUE CI, password_hash, full_name, role, specialty, license_number, phone, is_active)
  ├──< refresh_tokens (id PK, token_hash UNIQUE, user_id FK -> users.id, expires_at, is_used, replaced_by_token_hash)
  ├──1 athletes (id PK, user_id UNIQUE FK -> users.id, assigned_therapist_id FK -> users.id, recovery_week, study_group, fcm_device_token)
  │      ├──< sensor_data (id PK, athlete_id FK -> athletes.id, gs, sc, sl, pa, ts, hr, emg, received_at)
  │      ├──< exercise_logs (id PK, athlete_id FK -> athletes.id, exercises JSONB, session_date, completed, auto_generated, is_adaptive, study_group)
  │      ├──< pain_logs (id PK, athlete_id FK -> athletes.id, pain_level 0..10, location, notes, recorded_at)
  │      ├──< assessments (id PK, athlete_id FK -> athletes.id, therapist_id FK -> users.id, assessment_type, score, max_score, item_scores JSONB)
  │      └──< protocols (id PK, athlete_id FK -> athletes.id, therapist_id FK -> users.id, phase, exercises JSONB, frequency_per_week, duration_weeks, is_active)
  │             └──< protocol_audit_log (id PK, protocol_id FK -> protocols.id, athlete_id FK -> athletes.id, changed_by_user_id FK -> users.id, previous_values JSONB, new_values JSONB)
  └──< invites (id PK, email, therapist_id FK -> users.id, token UNIQUE, status, expires_at)
```

## 3. Running Migrations
Always run schema migrations against a **direct (non-pooled)** Neon connection string or via Neon's SQL editor/MCP:
```bash
psql "$DIRECT_DATABASE_URL" -f backend/backend/migrations/001_initial_schema.sql
```
Test migrations on a Neon branch first (`test` or a temporary branch) before applying to `main`.

## 4. Backup & Recovery (Neon PITR & Branching)
- **Point-in-Time Restore (PITR):** Neon retains WAL history (default 6 hours on free tier, configurable up to 30 days on paid tiers) allowing instant restore or copy-on-write branch creation at any past timestamp/LSN.
- **Pre-Migration Rollback Procedure:**
  1. Create a snapshot/branch before running any destructive or schema-altering migration.
  2. If a migration fails or causes regressions, restore `main` from the pre-migration branch or LSN, or revert using a down-migration script.
- **Logical Backups:** For external archival, run `pg_dump --format=custom --no-owner "$DIRECT_DATABASE_URL" > acl_rehab_backup.dump`.
