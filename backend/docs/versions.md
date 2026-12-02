# ACL Rehabilitation System — Version Documentation (`versions.md`)

This document provides a comprehensive technical reference for the ACL Rehabilitation application. It contains the baseline specification for **Version 1.0 (v1)**, the **Post-Build Verification Report**, and the technical roadmap, architectural upgrades, and schema modifications planned for **Version 2.0 (v2)**.

---

## 📅 Document Index
- [Version 1.0 (v1) — Current Baseline Specification](#-version-10-v1--current-baseline-specification)
  - [1. Project File & Directory Structure](#1-project-file--directory-structure)
  - [2. Detailed File & Module Responsibilities](#2-detailed-file--module-responsibilities)
  - [3. Database Architecture & Schema Specifications](#3-database-architecture--schema-specifications)
  - [4. Complete API Endpoint Reference](#4-complete-api-endpoint-reference)
  - [5. System Features & Design Patterns](#5-system-features--design-patterns)
- [Post-Build Verification & Audit Findings](#-post-build-verification--audit-findings)
  - [1. Item 1: Login Brute-Force Protection Verification](#1-item-1-login-brute-force-protection-verification)
  - [2. Item 2: Sensor Data Schema Synchronization (ESP32 BLE Firmware)](#2-item-2-sensor-data-schema-synchronization-esp32-ble-firmware)
  - [3. Item 3: Role Scope Audit (`admin` Role Removal from Docs)](#3-item-3-role-scope-audit-admin-role-removal-from-docs)
- [Version 2.0 (v2) — Planned Architecture & Roadmap](#-version-20-v2--planned-architecture--roadmap)
  - [1. Version 2 Goals & Overview](#1-version-2-goals--overview)
  - [2. Architectural & Infrastructure Upgrades](#2-architectural--infrastructure-upgrades)
  - [3. Database Schema Extensions for v2](#3-database-schema-extensions-for-v2)
  - [4. Planned v2 Endpoints](#4-planned-v2-endpoints)
  - [5. Migration Strategy from v1 to v2](#5-migration-strategy-from-v1-to-v2)

---

## 🚀 Version 1.0 (v1) — Current Baseline Specification

### 1. Project File & Directory Structure

```text
athelet-app/
├── backend/
│   ├── app/
│   │   ├── core/
│   │   │   ├── __init__.py
│   │   │   ├── config.py              # Environment settings & Pydantic BaseSettings
│   │   │   ├── exceptions.py          # Custom exception handlers & error schemas
│   │   │   └── security.py            # Password hashing, JWT creation/decoding, RBAC guards, brute-force limits
│   │   ├── db/
│   │   │   ├── __init__.py
│   │   │   ├── indexes.py             # MongoDB explicit index creation scripts
│   │   │   └── mongodb.py             # Motor async database connection lifecycle
│   │   ├── middleware/
│   │   │   ├── __init__.py
│   │   │   ├── logging.py             # Request/Response latency logging middleware
│   │   │   └── rate_limit.py          # Per-athlete sensor upload rate-limiting middleware
│   │   ├── models/
│   │   │   ├── __init__.py
│   │   │   ├── assessment.py         # Clinical assessment schemas
│   │   │   ├── athlete.py            # Athlete profile schemas
│   │   │   ├── common.py             # PyObjectId and base response models
│   │   │   ├── exercise.py           # Exercise log & plan schemas
│   │   │   ├── notification.py       # FCM token registration schemas
│   │   │   ├── pain.py               # NPRS pain log schemas
│   │   │   ├── protocol.py           # Rehab protocol schemas
│   │   │   ├── protocol_audit.py     # Protocol change audit schemas
│   │   │   ├── sensor.py             # Sensor batch packet & response schemas (gs, sc, sl, pa, ts)
│   │   │   └── user.py               # Auth & user schemas (athlete, therapist, researcher)
│   │   ├── repositories/
│   │   │   ├── __init__.py
│   │   │   ├── assessment_repo.py     # Data access layer for clinical assessments
│   │   │   ├── athlete_repo.py        # Data access layer for athlete profiles
│   │   │   ├── exercise_repo.py       # Data access layer for exercise logs
│   │   │   ├── pain_repo.py           # Data access layer for pain logs
│   │   │   ├── protocol_audit_repo.py # Data access layer for protocol audit trail
│   │   │   ├── protocol_repo.py       # Data access layer for protocols
│   │   │   ├── refresh_token_repo.py  # Data access layer for JWT refresh tokens
│   │   │   ├── sensor_repo.py         # Data access layer for raw sensor packets
│   │   │   └── user_repo.py           # Data access layer for user accounts
│   │   ├── routers/
│   │   │   ├── __init__.py
│   │   │   ├── assessments.py        # Assessment CRUD endpoints
│   │   │   ├── athletes.py           # Athlete profile management endpoints
│   │   │   ├── auth.py               # Registration, Login, Refresh, Logout endpoints
│   │   │   ├── exercises.py          # Exercise logging & auto-plan generation
│   │   │   ├── health.py             # Health check endpoint with real MongoDB ping
│   │   │   ├── notifications.py       # FCM device token management
│   │   │   ├── pain.py               # NPRS pain logging endpoints
│   │   │   ├── protocols.py          # Protocol management & audit history
│   │   │   ├── reports.py            # CSV streaming & PDF generation endpoints
│   │   │   ├── sensors.py            # Batched sensor ingestion & query endpoints
│   │   │   ├── therapist.py          # Therapist dashboard & patient alert endpoints
│   │   │   └── websocket.py          # Real-time WebSocket sensor stream
│   │   ├── services/
│   │   │   ├── __init__.py
│   │   │   ├── assessment_service.py  # Assessment business logic
│   │   │   ├── athlete_service.py     # Athlete profile business logic
│   │   │   ├── auth_service.py        # Auth logic, token rotation, brute-force tracking
│   │   │   ├── exercise_service.py    # Exercise management & rule auto-generator
│   │   │   ├── notification_service.py# FCM push notification dispatch
│   │   │   ├── pain_service.py        # Pain log recording logic
│   │   │   ├── protocol_service.py    # Protocol updates with automatic auditing
│   │   │   ├── report_service.py      # Async CSV streaming & PDF builder
│   │   │   ├── sensor_service.py      # Batch packet parsing & validation logic
│   │   │   └── therapist_service.py   # Computed missed-session alert processing
│   │   ├── utils/
│   │   │   └── __init__.py
│   │   ├── __init__.py
│   │   └── main.py                   # FastAPI app initialisation & lifespan configuration
│   ├── tests/
│   │   ├── unit/
│   │   │   ├── test_auth.py           # Auth & brute-force lockout tests
│   │   │   ├── test_notifications.py  # Push notification unit tests
│   │   │   ├── test_role_guards.py    # RBAC security tests (athlete/therapist/researcher)
│   │   │   ├── test_sensor_validation.py # Sensor packet payload validation tests (gs, sc, sl, pa, ts)
│   │   │   └── test_token_rotation.py # Refresh token rotation & theft detection tests
│   │   ├── __init__.py
│   │   └── conftest.py                # Pytest async fixtures & DB mocks
│   ├── .env                           # Environment configurations
│   ├── .env.example                   # Example environment variable template
│   ├── Dockerfile                     # Container deployment image setup
│   ├── README.md                      # Backend setup and documentation
│   └── requirements.txt               # Dependencies listing
└── docs/
    ├── PRD_FYP.docx                   # Project requirements document
    └── versions.md                    # System version documentation (This File)
```

---

### 2. Detailed File & Module Responsibilities

| File Path | Layer / Module | Primary Purpose & Key Logic |
| :--- | :--- | :--- |
| [`main.py`](file:///c:/Users/Muhammad%20Ali/Documents/Practice_project/athelet-app/backend/app/main.py) | Entry Point | Configures FastAPI app, lifespan setup (DB connection, indexes, Firebase, APScheduler cron job for daily exercise reminders at 08:00 UTC), CORS middleware, rate limiters, error handlers, and router mounts. |
| [`config.py`](file:///c:/Users/Muhammad%20Ali/Documents/Practice_project/athelet-app/backend/app/core/config.py) | Core / Config | Loads environment variables via Pydantic `BaseSettings` (`MONGODB_URI`, `JWT_SECRET`, `ALGORITHM`, `ACCESS_TOKEN_EXPIRE_MINUTES`, `REFRESH_TOKEN_EXPIRE_DAYS`, `FIREBASE_CREDENTIALS_PATH`). |
| [`security.py`](file:///c:/Users/Muhammad%20Ali/Documents/Practice_project/athelet-app/backend/app/core/security.py) | Core / Security | Implements Passlib bcrypt hashing, JWT access/refresh token generation and decoding, token rotation hash logic, login brute-force tracking (`check_brute_force`, `record_failed_login`, `reset_login_attempts`), and FastAPI dependencies (`get_current_user`, `require_role`). |
| [`exceptions.py`](file:///c:/Users/Muhammad%20Ali/Documents/Practice_project/athelet-app/backend/app/core/exceptions.py) | Core / Exceptions | Custom Exception classes (`AppException`, `CredentialsException`, `NotFoundException`, `PermissionDeniedException`, `ValidationException`) and uniform JSON response formatters. |
| [`mongodb.py`](file:///c:/Users/Muhammad%20Ali/Documents/Practice_project/athelet-app/backend/app/db/mongodb.py) | DB | Manages Motor `AsyncIOMotorClient` instance, connection setup, database object accessor (`get_database`), and graceful teardown (`close_mongo_connection`). |
| [`indexes.py`](file:///c:/Users/Muhammad%20Ali/Documents/Practice_project/athelet-app/backend/app/db/indexes.py) | DB | Ensures idempotent creation of MongoDB indexes (unique case-insensitive emails, compound sensor time-series indexes, refresh token TTL indexes, protocol audit indexes). |
| [`logging.py`](file:///c:/Users/Muhammad%20Ali/Documents/Practice_project/athelet-app/backend/app/middleware/logging.py) | Middleware | Intercepts HTTP requests to record process execution time, request method, path, and HTTP status code. |
| [`rate_limit.py`](file:///c:/Users/Muhammad%20Ali/Documents/Practice_project/athelet-app/backend/app/middleware/rate_limit.py) | Middleware | In-memory token-bucket / window rate limiter for sensor upload endpoints to prevent wearable device flooding. |
| **Models Layer (`models/*.py`)** | Data Contracts | Pydantic v2 schemas defining input validation and response serialisation: <br> • `user.py`: Register/Login/Token models (Roles: `athlete`, `therapist`, `researcher`) <br> • `athlete.py`: Profile data & recovery stage <br> • `exercise.py`: Plan & log validation <br> • `sensor.py`: Fault-tolerant packet validation (`gs`, `sc`, `sl`, `pa`, `ts`) <br> • `assessment.py`: ROM & functional test metrics <br> • `protocol.py`: Active rehabilitation phase <br> • `protocol_audit.py`: Audit history <br> • `pain.py`: NPRS scale 0-10 validation |
| **Repositories Layer (`repositories/*.py`)** | Persistence | Encapsulates direct MongoDB queries using Motor driver: <br> • `user_repo.py`: Find by email/ID, insert user <br> • `refresh_token_repo.py`: Token hash lookup, invalidate token family on reuse <br> • `athlete_repo.py`: Profile management & therapist association <br> • `exercise_repo.py`: Exercise logs CRUD <br> • `sensor_repo.py`: Bulk packet insertions & timestamp filtering <br> • `protocol_audit_repo.py`: Append audit records |
| **Services Layer (`services/*.py`)** | Business Logic | Business rules execution: <br> • `auth_service.py`: Generic error responses on login to prevent account enumeration, brute-force checking, refresh token rotation <br> • `exercise_service.py`: Auto-generates weekly exercise plans based on recovery week <br> • `therapist_service.py`: Computes missed-session alerts dynamically (2+ missed sessions in last 7 days) <br> • `report_service.py`: Memory-efficient chunked CSV generator and PDF summary compilation |
| **Routers Layer (`routers/*.py`)** | API Layer | HTTP REST controllers and WebSocket endpoints routing requests to services with role enforcement. |

---

### 3. Database Architecture & Schema Specifications

The system uses **MongoDB** as its primary datastore. Indexes are managed programmatically upon startup.

```mermaid
erDiagram
    USERS ||--o{ REFRESH_TOKENS : "owns"
    USERS ||--o| ATHLETES : "has profile"
    ATHLETES ||--o{ SENSOR_DATA : "generates"
    ATHLETES ||--o{ EXERCISE_LOGS : "performs"
    ATHLETES ||--o{ PAIN_LOGS : "reports"
    ATHLETES ||--o{ ASSESSMENTS : "undergoes"
    ATHLETES ||--o{ PROTOCOLS : "assigned"
    PROTOCOLS ||--o{ PROTOCOL_AUDIT_LOG : "audited by"
```

#### Collections & Indexing Summary

1. **`users` Collection**
   - **Fields**: `_id`, `email` (lowercase string), `password_hash` (bcrypt), `full_name`, `role` (`athlete` | `therapist` | `researcher`), `created_at`.
   - **Indexes**:
     - `idx_users_email_unique_ci`: Unique, case-insensitive index on `email`.

2. **`refresh_tokens` Collection**
   - **Fields**: `_id`, `token_hash` (SHA-256 string), `user_id` (str), `expires_at` (datetime), `used` (bool), `revoked` (bool), `created_at` (datetime).
   - **Indexes**:
     - `idx_refresh_tokens_hash`: Unique index on `token_hash`.
     - `idx_refresh_tokens_ttl`: TTL Index on `expires_at` (expireAfterSeconds=0) for automatic database cleanup.

3. **`athletes` Collection**
   - **Fields**: `_id`, `user_id` (str), `date_of_birth` (str), `injury_date` (str), `surgery_date` (str), `surgery_type` (str), `affected_limb` (`left` | `right`), `recovery_week` (int), `assigned_therapist_id` (str, optional), `fcm_device_token` (str, optional), `created_at`, `updated_at`.

4. **`sensor_data` Collection** (Matches ESP32 BLE Firmware)
   - **Fields**: `_id`, `athlete_id` (str), `gs` (float, gait speed m/s), `sc` (int, step count), `sl` (float, stride length m), `pa` (float, posture angle degrees), `ts` (int64 epoch seconds from device), `received_at` (datetime).
   - **Indexes**:
     - `idx_sensor_data_athlete_ts`: Compound index on `[("athlete_id", ASCENDING), ("ts", DESCENDING)]`.

5. **`exercise_logs` Collection**
   - **Fields**: `_id`, `athlete_id` (str), `exercise_name` (str), `target_sets` (int), `target_reps` (int), `target_rom` (float), `completed_sets` (int), `completed_reps` (int), `is_completed` (bool), `recovery_week` (int), `timestamp` (datetime).
   - **Indexes**:
     - `idx_exercise_logs_athlete`: Index on `athlete_id`.

6. **`pain_logs` Collection**
   - **Fields**: `_id`, `athlete_id` (str), `nprs_rating` (int, strictly constrained between 0 and 10), `swelling` (bool), `stiffness` (bool), `notes` (str), `timestamp` (datetime).
   - **Indexes**:
     - `idx_pain_logs_athlete`: Index on `athlete_id`.

7. **`assessments` Collection**
   - **Fields**: `_id`, `athlete_id` (str), `therapist_id` (str), `flexion_degrees` (float), `extension_degrees` (float), `y_balance_score` (float, optional), `single_hop_distance_cm` (float, optional), `quad_index_percent` (float, optional), `clinical_notes` (str), `date` (datetime).
   - **Indexes**:
     - `idx_assessments_athlete`: Index on `athlete_id`.

8. **`protocols` Collection**
   - **Fields**: `_id`, `athlete_id` (str), `therapist_id` (str), `phase` (int), `allowed_flexion_min` (float), `allowed_flexion_max` (float), `target_daily_reps` (int), `prescribed_exercises` (list[str]), `is_active` (bool), `created_at`, `updated_at`.

9. **`protocol_audit_log` Collection**
   - **Fields**: `_id`, `protocol_id` (str), `athlete_id` (str), `changed_by_user_id` (str), `previous_state` (dict), `new_state` (dict), `changed_at` (datetime).
   - **Indexes**:
     - `idx_protocol_audit_athlete_changed`: Compound index on `[("athlete_id", ASCENDING), ("changed_at", DESCENDING)]`.

---

### 4. Complete API Endpoint Reference

#### Authentication (`/api/v1/auth`)
- `POST /api/v1/auth/register` — Create new user account (`athlete`, `therapist`, `researcher`).
- `POST /api/v1/auth/login` — Authenticate credentials with brute-force protection (returns access token & refresh token).
- `POST /api/v1/auth/refresh` — Rotate refresh token (detects token reuse theft & revokes family on compromise).
- `POST /api/v1/auth/logout` — Revoke active refresh token.

#### Health (`/api/v1/health`)
- `GET /health` & `GET /api/v1/health` — Returns status of backend & pings MongoDB instance (HTTP 503 if DB disconnected).

#### Athlete Management (`/api/v1/athletes`)
- `POST /api/v1/athletes/` — Create athlete profile linked to user account.
- `GET /api/v1/athletes/me` — Retrieve current authenticated athlete's profile.
- `GET /api/v1/athletes/{athlete_id}` — Retrieve profile details by ID.
- `PUT /api/v1/athletes/{athlete_id}` — Update profile fields.
- `PUT /api/v1/athletes/{athlete_id}/assign-therapist` — Assign a therapist to an athlete (Requires `therapist` or `researcher` role).

#### Wearable Sensors (`/api/v1/sensors`)
- `POST /api/v1/sensors/upload` — Ingest batched IMU sensor packets (`gs`, `sc`, `sl`, `pa`, `ts`). Uses itemized validation so malformed packets do not discard the valid stream. Rate limited.
- `GET /api/v1/sensors/data/{athlete_id}` — Query sensor readings with pagination (`limit`, `skip`) and timestamp ranges (`ts_from`, `ts_to`).

#### Real-Time Stream (`/api/v1/ws`)
- `WebSocket /api/v1/ws/sensor/{athlete_id}?token={JWT}` — Real-time sensor stream relay. Authenticates token prior to connection handshake; verifies user is self or assigned therapist.

#### Exercises (`/api/v1/exercises`)
- `POST /api/v1/exercises/` — Log single exercise session.
- `GET /api/v1/exercises/{exercise_id}` — Retrieve specific exercise log.
- `GET /api/v1/exercises/athlete/{athlete_id}` — List exercise history for athlete.
- `PUT /api/v1/exercises/{exercise_id}/complete` — Mark exercise log as completed.
- `POST /api/v1/exercises/auto-generate` — Auto-generate custom exercise plan tailored to athlete's current recovery week.

#### Pain Logging (`/api/v1/pain`)
- `POST /api/v1/pain/` — Create pain log (Enforces NPRS score 0-10 validation).
- `GET /api/v1/pain/{pain_id}` — Retrieve specific pain log.
- `GET /api/v1/pain/athlete/{athlete_id}` — Retrieve all pain history for an athlete.

#### Clinical Assessments (`/api/v1/assessments`)
- `POST /api/v1/assessments/` — Record clinical assessment (Requires `therapist` role).
- `GET /api/v1/assessments/{assessment_id}` — Retrieve assessment record.
- `GET /api/v1/assessments/athlete/{athlete_id}` — Retrieve clinical history for athlete.

#### Rehabilitation Protocols & Audit (`/api/v1/protocols`)
- `POST /api/v1/protocols/` — Create protocol (Requires `therapist` role).
- `GET /api/v1/protocols/{protocol_id}` — View protocol details.
- `GET /api/v1/protocols/athlete/{athlete_id}` — List protocols for an athlete.
- `PUT /api/v1/protocols/{protocol_id}` — Modify protocol rules (Triggers automatic entry in `protocol_audit_log`).
- `GET /api/v1/protocols/{protocol_id}/audit` — Retrieve complete audit trail for protocol changes (Requires `therapist` or `researcher` role).

#### Therapist Panel (`/api/v1/therapist`)
- `GET /api/v1/therapist/patients` — List patients assigned to authenticated therapist.
- `GET /api/v1/therapist/patients/alerts` — List assigned patients with computed missed-session alerts (2+ missed sessions in last 7 days).

#### Reports & Export (`/api/v1/reports`)
- `GET /api/v1/reports/sensor-csv/{athlete_id}` — Stream sensor readings as CSV attachment using async memory-efficient chunking.
- `GET /api/v1/reports/pdf/{athlete_id}` — Generate downloadable PDF recovery report summary.

#### Push Notifications (`/api/v1/notifications`)
- `PUT /api/v1/notifications/device-token` — Register/Update FCM device token for push notifications.

---

### 5. System Features & Design Patterns

1. **Layered Architecture**: Strict separation of concerns (Routers → Services → Repositories → MongoDB).
2. **Refresh Token Rotation with Reuse Detection**: Protects against stolen tokens by revoking all active tokens if an expired or previously used token is presented.
3. **Role-Based Access Control (RBAC)**: Fine-grained permissions via `require_role()` dependency.
4. **Fault-Tolerant Sensor Ingestion**: Individual packet validation ensures invalid readings are rejected while valid packets in the batch are safely persisted.
5. **Background Scheduling**: Integrated `APScheduler` for automated daily exercise reminders dispatched via Firebase Cloud Messaging (FCM).

---

## 🔍 Post-Build Verification & Audit Findings

A complete verification audit was executed against the running backend to address 3 critical post-build verification items:

### 1. Item 1: Login Brute-Force Protection Verification
- **Status**: **CONFIRMED & FULLY OPERATIONAL**.
- **Code Execution Path**:
  - `app/services/auth_service.py` (`login()`): Invokes `check_brute_force(email_lower)` at line 81 before attempting user DB lookup or password verification.
  - `app/core/security.py` (`check_brute_force()`): Checks active lockout map. If 5 failed attempts occur within 15 minutes (`_WINDOW_SECONDS = 900`), it raises `HTTPException(status_code=429, detail="Too many login attempts. Please try again later.")`.
  - `app/services/auth_service.py`: Calls `record_failed_login(email_lower)` whenever user is missing, inactive, or password check fails.
  - `app/services/auth_service.py`: Calls `reset_login_attempts(email_lower)` upon successful login to clear attempt counters.
  - **Account Enumeration Prevention**: Returns identical generic error message (`"Invalid email or password"`, 401) for unknown email, inactive account, or incorrect password.
- **Unit Test Execution**: Executed `python -m pytest tests/unit/test_auth.py`. **9/9 tests passed successfully**.

### 2. Item 2: Sensor Data Schema Synchronization (ESP32 BLE Firmware)
- **Status**: **CONFIRMED & DOCUMENTATION SYNCHRONIZED**.
- **Source of Truth**: The ESP32 BLE firmware and backend `SensorPacket` schema (`app/models/sensor.py`) communicate using abbreviations:
  - `gs` (float): Gait speed (m/s)
  - `sc` (int): Step count
  - `sl` (float): Stride length (m)
  - `pa` (float): Posture angle (degrees)
  - `ts` (int64): Unix epoch timestamp from device
- **Audit Findings**: The initial draft of `versions.md` erroneously listed hypothetical fields (`knee_angle`, `accel`, `gyro`). The actual backend codebase and test suite (`tests/unit/test_sensor_validation.py`) use `gs`, `sc`, `sl`, `pa`, `ts`.
- **Action Taken**: `versions.md` was updated to accurately document the true schema fields (`gs`, `sc`, `sl`, `pa`, `ts`).

### 3. Item 3: Role Scope Audit (`admin` Role Removal from Docs)
- **Status**: **CONFIRMED & PRD SCOPE PRESERVED**.
- **Code Audit**: Inspected `app/models/user.py`. The `UserRole` enum strictly contains only the 3 PRD roles:
  ```python
  class UserRole(str, Enum):
      ATHLETE = "athlete"
      THERAPIST = "therapist"
      RESEARCHER = "researcher"
  ```
- **Audit Findings**: No `admin` role exists in the backend code, role-guard dependencies, or database schemas. The previous draft of `versions.md` included an accidental mention of `admin` in the schema overview table.
- **Action Taken**: Removed all erroneous `admin` references from `versions.md` to keep documentation 100% aligned with the codebase.

---

## 🚀 Version 2.0 (v2) — Planned Architecture & Roadmap

### 1. Version 2 Goals & Overview

Version 2.0 transforms the single-instance backend into a **distributed, highly-scalable, production-grade cloud architecture**. It introduces advanced analytics, dynamic ML recovery scoring, multi-tenant organization support, and enhanced security options.

---

### 2. Architectural & Infrastructure Upgrades

```mermaid
graph TD
    Client[Wearable / Mobile / Web Clients] --> ALB[Application Load Balancer / Nginx]
    ALB --> Inst1[FastAPI Instance 1]
    ALB --> Inst2[FastAPI Instance 2]
    Inst1 <--> Redis[(Redis Cluster: Cache / RateLimit / PubSub)]
    Inst2 <--> Redis[(Redis Cluster: Cache / RateLimit / PubSub)]
    Inst1 <--> Mongo[(MongoDB Replica Set)]
    Inst2 <--> Mongo[(MongoDB Replica Set)]
    Redis <--> Worker[Celery / ARQ Distributed Workers]
```

1. **Redis Centralized Caching & Distributed Lock**:
   - Replace in-memory rate limiting (`SensorRateLimitMiddleware`) and login brute-force tracking (`_login_attempts`, `_lockouts`) with Redis-backed Sliding Window Rate Limiter.
   - Centralize token blacklist and login lockout trackers across instances.
2. **WebSocket Scaling via Redis Pub/Sub**:
   - Allow multi-node FastAPI deployments to broadcast real-time sensor streams seamlessly using Redis Channels.
3. **Distributed Task Queue (Celery / ARQ)**:
   - Migrate scheduled background tasks (e.g. FCM push reminders, PDF report generation, heavy sensor data CSV processing) from in-process `APScheduler` to external worker nodes.
4. **API Version Routing**:
   - Router structure will explicitly support `/api/v2` while retaining `/api/v1` compatibility.

---

### 3. Database Schema Extensions for v2

#### New Collections Planned in v2

1. **`sensor_sessions` Collection**
   - Stores aggregated session metadata rather than isolated raw data streams.
   - **Fields**: `_id`, `athlete_id`, `session_id`, `start_time`, `end_time`, `exercise_type`, `total_reps`, `max_flexion`, `min_extension`, `avg_velocity`, `compliance_score`.

2. **`athlete_recovery_scores` Collection**
   - Computed AI/ML recovery indices.
   - **Fields**: `_id`, `athlete_id`, `date`, `overall_readiness_score` (0-100), `fatigue_index`, `symmetry_ratio` (injured vs healthy leg), `recommended_intensity`.

3. **`clinics` Collection (Multi-Tenancy)**
   - **Fields**: `_id`, `name`, `license_number`, `admin_user_ids`, `therapist_user_ids`, `created_at`.

---

### 4. Planned v2 Endpoints

#### Auth & Security Additions (`/api/v2/auth`)
- `POST /api/v2/auth/mfa/enable` — Initiate TOTP 2-Factor Authentication setup.
- `POST /api/v2/auth/sso/google` — OAuth2 Single Sign-On integration.

#### Session Lifecycle (`/api/v2/sessions`)
- `POST /api/v2/sessions/start` — Mark start of a structured sensor recording session.
- `POST /api/v2/sessions/{session_id}/stop` — End recording session and trigger background calculation of session metrics.

#### Analytics & AI Insights (`/api/v2/analytics`)
- `GET /api/v2/analytics/athlete/{athlete_id}/recovery-score` — Fetch AI-computed recovery score and ROM progression.
- `GET /api/v2/analytics/athlete/{athlete_id}/symmetry` — Quad strength & motion symmetry analysis.

#### Clinical Templates (`/api/v2/therapist`)
- `POST /api/v2/therapist/protocols/templates` — Create protocol templates for quick assignment to new patients.
- `POST /api/v2/therapist/patients/bulk-assign` — Bulk patient management for clinical administrators.

---

### 5. Migration Strategy from v1 to v2

1. **Zero-Downtime Database Migration**:
   - Write schema migration scripts using `motor` / `pymongo` to populate `sensor_sessions` from existing historical `sensor_data`.
2. **Backward Compatibility**:
   - Maintain `/api/v1` routes without breaking changes during mobile app transition phases.
3. **Redis Infrastructure Deployment**:
   - Spin up Redis Sentinel / Cluster instance on cloud environment prior to updating rate-limiting middleware.
