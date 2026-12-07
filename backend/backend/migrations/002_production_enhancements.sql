-- ============================================================================
-- Psycopia (Care360) ACL Rehab — Production Enhancements Schema
-- Migration: 002_production_enhancements.sql
-- Non-destructive additive columns + protocols.phase TEXT normalization
-- ============================================================================

-- 1. Athlete clinical profile, pain severity snapshot, and therapist diet/care plan
ALTER TABLE athletes
    ADD COLUMN IF NOT EXISTS pain_severity INT CHECK (pain_severity IS NULL OR (pain_severity BETWEEN 0 AND 10)),
    ADD COLUMN IF NOT EXISTS pain_locations TEXT,
    ADD COLUMN IF NOT EXISTS injury_notes TEXT,
    ADD COLUMN IF NOT EXISTS diet_plan TEXT;

-- 2. Exercise logs: therapist prescription metadata, diet/care notes & athlete pop-up ack
ALTER TABLE exercise_logs
    ADD COLUMN IF NOT EXISTS plan_title TEXT,
    ADD COLUMN IF NOT EXISTS diet_notes TEXT,
    ADD COLUMN IF NOT EXISTS prescribed_by_therapist BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS therapist_id UUID REFERENCES users(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS acknowledged_by_athlete BOOLEAN NOT NULL DEFAULT FALSE;

CREATE INDEX IF NOT EXISTS idx_exercise_logs_athlete_prescribed
    ON exercise_logs (athlete_id, prescribed_by_therapist, session_date DESC);

-- 3. Align protocols.phase with Pydantic phase identifiers ('phase_1'..'phase_4','return_to_sport')
DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM information_schema.columns
        WHERE table_schema = 'public'
          AND table_name = 'protocols'
          AND column_name = 'phase'
          AND data_type <> 'text'
    ) THEN
        ALTER TABLE protocols DROP CONSTRAINT IF EXISTS protocols_phase_check;
        ALTER TABLE protocols
            ALTER COLUMN phase TYPE TEXT
            USING (
                CASE
                    WHEN phase::text IN ('1', '2', '3', '4') THEN 'phase_' || phase::text
                    ELSE 'return_to_sport'
                END
            );
        ALTER TABLE protocols
            ADD CONSTRAINT protocols_phase_check
            CHECK (phase IN ('phase_1', 'phase_2', 'phase_3', 'phase_4', 'return_to_sport'));
    END IF;
END $$;
