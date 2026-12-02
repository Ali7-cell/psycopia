-- ============================================================================
-- Psycopia (Care360) ACL Rehab — Initial PostgreSQL Schema (Neon Postgres 17)
-- Migration: 001_initial_schema.sql
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- 1. Users (athlete, therapist, researcher)
CREATE TABLE IF NOT EXISTS users (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    email           TEXT NOT NULL,
    password_hash   TEXT NOT NULL,
    full_name       TEXT NOT NULL,
    role            TEXT NOT NULL CHECK (role IN ('athlete', 'therapist', 'researcher')),
    specialty       TEXT,
    license_number  TEXT,
    phone           TEXT,
    is_active       BOOLEAN NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_users_email_lower
    ON users (LOWER(email));

-- 2. Refresh Tokens (SHA-256 hashed, rotation + reuse detection)
CREATE TABLE IF NOT EXISTS refresh_tokens (
    id                      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    token_hash              TEXT NOT NULL UNIQUE,
    user_id                 UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    expires_at              TIMESTAMPTZ NOT NULL,
    is_used                 BOOLEAN NOT NULL DEFAULT FALSE,
    used_at                 TIMESTAMPTZ,
    replaced_by_token_hash  TEXT,
    created_at              TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_refresh_tokens_user_id
    ON refresh_tokens (user_id);

CREATE INDEX IF NOT EXISTS idx_refresh_tokens_expires_at
    ON refresh_tokens (expires_at);

-- 3. Athletes (1-to-1 profile for athlete users)
CREATE TABLE IF NOT EXISTS athletes (
    id                      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id                 UUID NOT NULL UNIQUE REFERENCES users(id) ON DELETE CASCADE,
    age                     INT CHECK (age IS NULL OR (age BETWEEN 10 AND 100)),
    gender                  TEXT CHECK (gender IS NULL OR gender IN ('male', 'female', 'other')),
    sport                   TEXT,
    injury_date             DATE,
    surgery_date            DATE,
    recovery_week           INT NOT NULL DEFAULT 1 CHECK (recovery_week BETWEEN 1 AND 104),
    assigned_therapist_id   UUID REFERENCES users(id) ON DELETE SET NULL,
    study_group             TEXT CHECK (study_group IS NULL OR study_group IN ('intervention', 'control')),
    fcm_device_token        TEXT,
    created_at              TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at              TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_athletes_assigned_therapist
    ON athletes (assigned_therapist_id);

CREATE INDEX IF NOT EXISTS idx_athletes_fcm_token
    ON athletes (id)
    WHERE fcm_device_token IS NOT NULL AND fcm_device_token <> '';

-- 4. Therapist Invites
CREATE TABLE IF NOT EXISTS invites (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    email           TEXT NOT NULL,
    therapist_id    UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    token           TEXT NOT NULL UNIQUE,
    status          TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'accepted', 'expired', 'revoked')),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    expires_at      TIMESTAMPTZ NOT NULL,
    accepted_at     TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_invites_email_lower
    ON invites (LOWER(email));

CREATE INDEX IF NOT EXISTS idx_invites_therapist_id
    ON invites (therapist_id);

-- 5. Wearable Sensor Data (WitMotion WT901BLECL / ESP32 BLE telemetry)
CREATE TABLE IF NOT EXISTS sensor_data (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    athlete_id      UUID NOT NULL REFERENCES athletes(id) ON DELETE CASCADE,
    gs              DOUBLE PRECISION NOT NULL CHECK (gs >= 0.0 AND gs <= 10.0),
    sc              INT NOT NULL CHECK (sc >= 0 AND sc <= 100000),
    sl              DOUBLE PRECISION NOT NULL CHECK (sl >= 0.0 AND sl <= 5.0),
    pa              DOUBLE PRECISION NOT NULL CHECK (pa >= -180.0 AND pa <= 180.0),
    ts              BIGINT NOT NULL CHECK (ts > 0),
    hr              INT CHECK (hr IS NULL OR (hr BETWEEN 30 AND 220)),
    emg             DOUBLE PRECISION CHECK (emg IS NULL OR (emg >= 0.0 AND emg <= 100.0)),
    received_at     TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_sensor_data_athlete_ts
    ON sensor_data (athlete_id, ts DESC);

-- 6. Exercise Logs & Rehab Plans
CREATE TABLE IF NOT EXISTS exercise_logs (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    athlete_id      UUID NOT NULL REFERENCES athletes(id) ON DELETE CASCADE,
    exercises       JSONB NOT NULL DEFAULT '[]'::jsonb,
    session_date    TIMESTAMPTZ NOT NULL DEFAULT now(),
    completed       BOOLEAN NOT NULL DEFAULT FALSE,
    notes           TEXT,
    auto_generated  BOOLEAN NOT NULL DEFAULT FALSE,
    is_adaptive     BOOLEAN NOT NULL DEFAULT FALSE,
    study_group     TEXT CHECK (study_group IS NULL OR study_group IN ('intervention', 'control')),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_exercise_logs_athlete_date
    ON exercise_logs (athlete_id, session_date DESC);

-- 7. Pain Logs (NPRS 0-10)
CREATE TABLE IF NOT EXISTS pain_logs (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    athlete_id      UUID NOT NULL REFERENCES athletes(id) ON DELETE CASCADE,
    pain_level      INT NOT NULL CHECK (pain_level BETWEEN 0 AND 10),
    location        TEXT NOT NULL,
    notes           TEXT,
    recorded_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_pain_logs_athlete_recorded
    ON pain_logs (athlete_id, recorded_at DESC);

-- 8. Clinical Assessments (IKDC, Y-Balance, MMT, Lysholm, Single-Leg Hop, LEFS)
CREATE TABLE IF NOT EXISTS assessments (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    athlete_id      UUID NOT NULL REFERENCES athletes(id) ON DELETE CASCADE,
    therapist_id    UUID NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    assessment_type TEXT NOT NULL CHECK (assessment_type IN ('ikdc', 'y_balance', 'mmt', 'lysholm', 'single_leg_hop', 'lefs')),
    score           DOUBLE PRECISION NOT NULL CHECK (score >= 0.0 AND score <= 1000.0),
    max_score       DOUBLE PRECISION,
    item_scores     JSONB,
    notes           TEXT,
    assessed_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_assessments_athlete_date
    ON assessments (athlete_id, assessed_at DESC);

CREATE INDEX IF NOT EXISTS idx_assessments_therapist_id
    ON assessments (therapist_id);

-- 9. Rehabilitation Protocols
CREATE TABLE IF NOT EXISTS protocols (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    athlete_id          UUID NOT NULL REFERENCES athletes(id) ON DELETE CASCADE,
    therapist_id        UUID NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    title               TEXT NOT NULL,
    description         TEXT,
    phase               INT NOT NULL CHECK (phase BETWEEN 1 AND 6),
    exercises           JSONB NOT NULL DEFAULT '[]'::jsonb,
    frequency_per_week  INT NOT NULL CHECK (frequency_per_week BETWEEN 1 AND 14),
    duration_weeks      INT NOT NULL CHECK (duration_weeks BETWEEN 1 AND 52),
    notes               TEXT,
    is_active           BOOLEAN NOT NULL DEFAULT TRUE,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_protocols_athlete_active
    ON protocols (athlete_id, is_active);

CREATE INDEX IF NOT EXISTS idx_protocols_therapist_id
    ON protocols (therapist_id);

-- 10. Protocol Audit Log
CREATE TABLE IF NOT EXISTS protocol_audit_log (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    protocol_id         UUID NOT NULL REFERENCES protocols(id) ON DELETE CASCADE,
    athlete_id          UUID NOT NULL REFERENCES athletes(id) ON DELETE CASCADE,
    changed_by_user_id  UUID NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    changed_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
    previous_values     JSONB NOT NULL DEFAULT '{}'::jsonb,
    new_values          JSONB NOT NULL DEFAULT '{}'::jsonb
);

CREATE INDEX IF NOT EXISTS idx_protocol_audit_protocol_changed
    ON protocol_audit_log (protocol_id, changed_at DESC);

CREATE INDEX IF NOT EXISTS idx_protocol_audit_athlete_changed
    ON protocol_audit_log (athlete_id, changed_at DESC);
