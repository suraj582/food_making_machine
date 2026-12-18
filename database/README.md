# PostgreSQL database

Apply every file in `migrations/` in numeric order with a database owner account before starting the backend. Migration 001 creates identity, session, role/permission, machine, food, recipe, preparation, telemetry, fault, notification, audit and passive MQTT inbox tables. Migration 002 adds nullable estimated preparation seconds to recipes; values must come from an approved catalogue source. Migration 003 permits raw MQTT payload bytes to be stored as Base64 without assuming a text encoding. Migration 004 enforces at most one active preparation session per machine; inspect and resolve any pre-existing duplicates before applying it.

Create a restricted PostgreSQL login named food_machine_app and apply grant_runtime.sql after migrations. The backend uses only these table rights. Keep the migration/database owner credential separate from FM_DATABASE_URL.

The initial operator role can read application data. It has no machine-control permission. The role matrix remains pending product review; do not grant control permissions until the product owner and machine safety authority approve them.

Choose backup and retention schedules after the operational RPO/RTO and telemetry volume are agreed. Backup and restore commands are documented in docs/operations.md; test them against the target before production.

After migration 004, run `bash tests/active_session_constraint_smoke.sh` with `FM_DATABASE_ADMIN_URL` set to a disposable or test database to verify that duplicate active sessions are rejected. The script rolls back all fixture rows.
