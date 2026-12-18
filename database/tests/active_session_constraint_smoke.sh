#!/usr/bin/env bash
set -euo pipefail

: "${FM_DATABASE_ADMIN_URL:?Set FM_DATABASE_ADMIN_URL to a disposable or test database}"

psql "$FM_DATABASE_ADMIN_URL" --set=ON_ERROR_STOP=1 <<'SQL'
BEGIN;
DO $$
DECLARE
    test_machine_id UUID;
BEGIN
    INSERT INTO machines(machine_key, name)
    VALUES ('constraint-test-' || gen_random_uuid()::text, 'Temporary constraint test')
    RETURNING id INTO test_machine_id;

    INSERT INTO preparation_sessions(machine_id, status)
    VALUES (test_machine_id, 'preparing');

    BEGIN
        INSERT INTO preparation_sessions(machine_id, status)
        VALUES (test_machine_id, 'pending');
        RAISE EXCEPTION 'A second active preparation was unexpectedly accepted';
    EXCEPTION
        WHEN unique_violation THEN NULL;
    END;

    UPDATE preparation_sessions
    SET status = 'completed', completed_at = now()
    WHERE machine_id = test_machine_id AND status = 'preparing';

    INSERT INTO preparation_sessions(machine_id, status)
    VALUES (test_machine_id, 'pending');
END
$$;
ROLLBACK;
SQL

printf 'One-active-preparation-per-machine constraint: passed (transaction rolled back)\n'
