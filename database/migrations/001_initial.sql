BEGIN;

CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE IF NOT EXISTS app_roles (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    role_key TEXT NOT NULL UNIQUE,
    display_name TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS app_permissions (
    permission_key TEXT PRIMARY KEY,
    description TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS app_role_permissions (
    role_id UUID NOT NULL REFERENCES app_roles(id) ON DELETE CASCADE,
    permission_key TEXT NOT NULL REFERENCES app_permissions(permission_key) ON DELETE CASCADE,
    PRIMARY KEY (role_id, permission_key)
);
CREATE TABLE IF NOT EXISTS users (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    username TEXT NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    role_id UUID NOT NULL REFERENCES app_roles(id),
    failed_login_count INTEGER NOT NULL DEFAULT 0 CHECK (failed_login_count >= 0),
    locked_until TIMESTAMPTZ,
    password_changed_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    disabled_at TIMESTAMPTZ
);
CREATE TABLE IF NOT EXISTS user_sessions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    token_hash TEXT NOT NULL UNIQUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    expires_at TIMESTAMPTZ NOT NULL,
    revoked_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS user_sessions_active_idx ON user_sessions(token_hash, expires_at) WHERE revoked_at IS NULL;

CREATE TABLE IF NOT EXISTS machines (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    machine_key TEXT NOT NULL UNIQUE,
    name TEXT NOT NULL,
    serial_number TEXT,
    enabled BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS foods (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    food_key TEXT NOT NULL UNIQUE,
    name TEXT NOT NULL,
    description TEXT NOT NULL DEFAULT '',
    category TEXT NOT NULL DEFAULT '',
    image_url TEXT,
    available BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS recipes (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    recipe_key TEXT NOT NULL UNIQUE,
    food_id UUID NOT NULL REFERENCES foods(id),
    machine_id UUID REFERENCES machines(id),
    approved BOOLEAN NOT NULL DEFAULT FALSE,
    configuration JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS preparation_sessions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    machine_id UUID NOT NULL REFERENCES machines(id),
    food_id UUID REFERENCES foods(id),
    recipe_id UUID REFERENCES recipes(id),
    requested_by UUID REFERENCES users(id),
    status TEXT NOT NULL CHECK (status IN ('pending','acknowledged','preparing','completed','cancelled','rejected','timed_out','failed','unknown')),
    started_at TIMESTAMPTZ,
    completed_at TIMESTAMPTZ,
    result JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS preparation_sessions_started_idx ON preparation_sessions(started_at DESC);
CREATE INDEX IF NOT EXISTS preparation_sessions_machine_idx ON preparation_sessions(machine_id, created_at DESC);
CREATE TABLE IF NOT EXISTS preparation_events (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    preparation_id UUID NOT NULL REFERENCES preparation_sessions(id) ON DELETE CASCADE,
    event_type TEXT NOT NULL,
    event_data JSONB NOT NULL DEFAULT '{}'::jsonb,
    occurred_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS preparation_events_session_idx ON preparation_events(preparation_id, occurred_at);

CREATE TABLE IF NOT EXISTS machine_telemetry (
    id BIGSERIAL PRIMARY KEY,
    machine_id UUID REFERENCES machines(id),
    source_topic TEXT NOT NULL,
    payload JSONB NOT NULL,
    received_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    source_timestamp TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS machine_telemetry_received_idx ON machine_telemetry(received_at DESC);
CREATE TABLE IF NOT EXISTS machine_faults (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    machine_id UUID NOT NULL REFERENCES machines(id),
    fault_code TEXT,
    message TEXT NOT NULL,
    severity TEXT NOT NULL DEFAULT 'unknown',
    active BOOLEAN NOT NULL DEFAULT TRUE,
    reported_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    cleared_at TIMESTAMPTZ
);
CREATE TABLE IF NOT EXISTS notifications (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID REFERENCES users(id),
    machine_id UUID REFERENCES machines(id),
    event_type TEXT NOT NULL,
    title TEXT NOT NULL,
    message TEXT NOT NULL,
    read_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS audit_logs (
    id BIGSERIAL PRIMARY KEY,
    user_id UUID REFERENCES users(id),
    action TEXT NOT NULL,
    resource_type TEXT,
    resource_id TEXT,
    outcome TEXT NOT NULL,
    correlation_id TEXT,
    metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS audit_logs_created_idx ON audit_logs(created_at DESC);
CREATE TABLE IF NOT EXISTS machine_message_inbox (
    id BIGSERIAL PRIMARY KEY,
    source_topic TEXT NOT NULL,
    payload_text TEXT,
    payload_base64 TEXT,
    qos SMALLINT NOT NULL CHECK (qos BETWEEN 0 AND 2),
    retained BOOLEAN NOT NULL DEFAULT FALSE,
    received_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT machine_message_inbox_payload_present
        CHECK (payload_text IS NOT NULL OR payload_base64 IS NOT NULL)
);
CREATE INDEX IF NOT EXISTS machine_message_inbox_received_idx ON machine_message_inbox(received_at DESC);

INSERT INTO app_roles(role_key, display_name) VALUES ('operator', 'Operator') ON CONFLICT DO NOTHING;
INSERT INTO app_permissions(permission_key, description) VALUES
    ('machines:read', 'View configured machine identity and status'),
    ('foods:read', 'View configured foods and approved catalogue entries'),
    ('preparations:read', 'View persisted preparation history'),
    ('events:read', 'View machine and application events')
ON CONFLICT DO NOTHING;
INSERT INTO app_role_permissions(role_id, permission_key)
SELECT r.id, p.permission_key FROM app_roles r CROSS JOIN app_permissions p
WHERE r.role_key = 'operator'
ON CONFLICT DO NOTHING;
COMMIT;
