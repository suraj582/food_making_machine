BEGIN;

INSERT INTO app_roles(role_key, display_name)
VALUES ('admin', 'Admin')
ON CONFLICT (role_key) DO UPDATE SET display_name = EXCLUDED.display_name;

-- Admin receives every currently implemented read permission. The physical
-- machine control permission is deliberately not seeded in this project.
INSERT INTO app_role_permissions(role_id, permission_key)
SELECT r.id, p.permission_key
FROM app_roles r CROSS JOIN app_permissions p
WHERE r.role_key = 'admin'
  AND p.permission_key <> 'machine:control'
ON CONFLICT DO NOTHING;

COMMIT;
