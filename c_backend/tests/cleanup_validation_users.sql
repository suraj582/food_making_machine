DELETE FROM audit_logs WHERE user_id IN (
    SELECT id FROM users WHERE username LIKE 'validation\_%' ESCAPE '\'
);
DELETE FROM users WHERE username LIKE 'validation\_%' ESCAPE '\';
