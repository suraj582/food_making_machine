-- Enforce FR-035 independently of client-side duplicate-submit protection.
-- Resolve any existing duplicate active rows before applying this migration.
CREATE UNIQUE INDEX IF NOT EXISTS preparation_sessions_one_active_per_machine_idx
    ON preparation_sessions(machine_id)
    WHERE status IN ('pending', 'acknowledged', 'preparing');
