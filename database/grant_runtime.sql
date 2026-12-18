DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'food_machine_app') THEN
        RAISE EXCEPTION 'Create the restricted food_machine_app database role before applying runtime grants';
    END IF;
END
$$;

GRANT CONNECT ON DATABASE food_machine TO food_machine_app;
GRANT USAGE ON SCHEMA public TO food_machine_app;
GRANT SELECT ON app_roles, app_permissions, app_role_permissions TO food_machine_app;
GRANT SELECT, INSERT, UPDATE ON users, user_sessions TO food_machine_app;
GRANT SELECT ON machines, foods, recipes, preparation_sessions, preparation_events,
    machine_faults, notifications TO food_machine_app;
GRANT INSERT ON audit_logs, machine_message_inbox, machine_telemetry TO food_machine_app;
GRANT USAGE, SELECT ON SEQUENCE audit_logs_id_seq, machine_message_inbox_id_seq,
    machine_telemetry_id_seq TO food_machine_app;
