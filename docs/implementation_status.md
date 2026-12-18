# Implementation status

## Verified locally

- Flutter 3.50.2 app formatting and analyzer pass with no issues.
- Five Flutter tests pass: authenticated API error handling, login failure behavior, light/dark themes, dark-surface contrast and minimum touch target sizing, plus logout completion while server revocation is pending.
- Settings offers persistent light/dark theme selection using the configured secure storage provider.
- Settings shows broker connection status while withholding broker addresses and credentials.
- Authenticated API responses with HTTP 401 expire the local session and return the app to sign-in; unauthenticated login failures do not trigger session expiry. API-client tests cover both cases.
- Password change now updates the password, revokes other sessions and records its audit event in one atomic database statement; the C backend compiles with this change.
- Login now distinguishes invalid credentials from unavailable authentication services. Session creation atomically rechecks the password hash, account state and lockout window while resetting failed attempts and writing the success audit; denied-login counter updates and audit writes share one statement.
- Authentication clears token-hash stack buffers, parsed password strings and raw HTTP request bodies after use; request growth no longer reallocates and leaves prior password copies.
- Session identity lookup for `/auth/me`, logout auditing and blocked-command auditing no longer depends on `machines:read`; resource endpoints retain permission checks.
- Linux Flutter release bundle built in Ubuntu 26.04 WSL using Linux desktop libraries.
- Refreshed the Linux bundle from the current Flutter sources using an isolated Flutter 3.50.2 Linux SDK; its archive SHA-256 matched Google's published release manifest.
- Refreshed `dist/food-machine-linux-x86_64-0.1.0.tar.gz` after adding explicit refresh actions and local-first sign-out behavior. Linux release build completed in Ubuntu WSL; current package SHA-256: `53a3301c32b1fad81ed369dc5db0e070d67277cbcd1c756410a3bcfa600b43c5`.
- Added `deploy/package-backend-linux.sh` and generated `dist/food-machine-backend-linux-x86_64-0.1.0.tar.gz` with the backend, systemd unit, environment template, migrations and grants. The packaged executable hash matches the C build output.
- Backend package regenerated with migration 004 after MQTT worker and least-privilege auth fixes; the packaged executable matches the current C build. Current archive SHA-256: `0ac7fd7e98d1871931839c6296d8d26ae6ef20ab53abc6ca4096ad22d076acb4`; executable SHA-256: `7565a851608f6d6126fb5e4e446a98534cf09d3ac53b0bf15c65ac9a86a0cfec`.
- The packaged app launched in WSL with GNOME Keyring/Secret Service available and displayed the sign-in screen plus backend-unavailable and control-pending states. This verifies WSL desktop startup only, not the production tablet or persistent-secret write path.
- During this continuation, `flutter analyze` reported no issues, `flutter test` passed all four existing tests, and the Linux release bundle rebuilt successfully. C backend rebuilt with the repository warning flags and no compiler warnings.
- Dashboard, machine, food and event screens now offer explicit refresh actions for their cached backend records; history and live preparation already had refresh controls.
- Sign-out now deletes the local secure token and returns the UI to login before attempting best-effort server-side revocation, so an unavailable backend cannot hold the signed-in surface open.
- A regression test verifies sign-out clears the secure token and completes before a deliberately stalled logout response is released.
- `deploy/package-linux.sh` produced a versioned `x86_64` client archive; archive contents include the app bundle, launcher and install notes.
- `ldd` resolved the packaged executable's shared libraries on the Ubuntu WSL build host; target-tablet runtime compatibility remains unverified.
- Dashboard checks backend, database and broker health every 10 seconds while visible; machine status remains unknown unless trusted configured records provide it.
- Dashboard summarizes a persisted active preparation record and labels it as recorded status; live progress and sensor readings remain unavailable until a verified machine interface exists.
- Preparation history API and tablet show persisted completion time and elapsed duration when available; missing completion data stays explicitly unavailable.
- Preparation history search and exact status filtering now run on the backend before pagination; the tablet debounces search and discards stale in-flight responses.
- Events API scopes user-specific notifications to the signed-in user and leaves broadcast notifications and authorized machine faults visible.
- Tablet/backend trust boundary is documented as a local-first, loopback HTTP REST API with 10-second health polling. Remote exposure remains disabled pending TLS and topology approval (OD-04/OD-05).
- C backend now rejects non-loopback IPv4 bind addresses until remote TLS deployment is designed and approved.
- The systemd unit now runs with an unprivileged account, a managed state directory, no Linux capabilities, restricted address families, and kernel/filesystem hardening. Target-host service installation remains unverified.
- C backend built with GCC 15 and libmicrohttpd/libpq/libmosquitto/jansson/OpenSSL.
- MQTT health states are shared between the Mosquitto network thread and HTTP requests through a C11 atomic state; invalid setup, connection attempts, disconnects and failures are reported distinctly.
- MQTT callbacks now place bounded inbox records onto a 64-message queue; a separate worker performs PostgreSQL writes and drains pending entries during graceful shutdown. Queue overflow drops and logs messages, so the passive inbox remains best-effort and is not a durable ingestion guarantee.
- Broker authentication now requires both username and password; anonymous access is allowed only with the explicit plaintext loopback development override. Nonlocal brokers require TLS.
- `c_backend/tests/mqtt_inbox_smoke.sh` passed against a temporary loopback Mosquitto 2.0.22 broker: the C client connected, subscribed to an explicit test topic, and persisted one test payload in the inbox. The broker and payload were removed after the check; this is not machine, TLS or production-broker evidence.
- Revalidated all SQL migrations, runtime grants and repeatability in isolated temporary PostgreSQL 18 clusters; each cluster was removed after the check.
- A full custom-format PostgreSQL owner-role dump was restored into a separate temporary database and a temporary configured-machine row was verified in the restored copy. Updated the operations guide to use the protected owner/migration connection for complete dumps; do not use the restricted runtime URL.
- Re-ran `c_backend/tests/mqtt_inbox_smoke.sh` against a temporary PostgreSQL 18 database and anonymous loopback Mosquitto broker after the queue-worker change. The MQTT message reached the inbox through the worker; the script removed its payload and the temporary database/broker were removed after the run. This is local software-integration evidence only, not production-broker or machine evidence.
- API smoke testing exposed and fixed a PostgreSQL parameter typing error in both successful and denied-login audit JSON writes. `c_backend/tests/api_smoke.sh` passed against a temporary PostgreSQL database and backend using the restricted `food_machine_app` runtime role: account provisioning, login, identity, password change, old-password rejection, food metadata, read endpoints, denied control, health and logout. The test removed its uniquely generated validation user and audit rows. The MQTT inbox smoke test also passed with that restricted role; the database owner URL was used only for migrations and test cleanup. Temporary state was discarded.
- Protected API routes now distinguish missing/invalid sessions (`401`), valid sessions lacking permission (`403`) and unavailable authorization storage (`503`). Updated API smoke coverage confirmed anonymous and invalid-session requests return `401`, while a signed-in operator without control permission receives `403`.
- Login and password-change audit inserts remain in their atomic database statements without requiring runtime `SELECT` on `audit_logs`; this preserves the restricted database grant boundary while allowing sign-in and password changes to complete.
- Migration 004 adds a partial unique index preventing more than one `pending`, `acknowledged` or `preparing` session per machine. A PostgreSQL check confirmed a second active row is rejected and another session is accepted after the first becomes terminal. Existing duplicate active rows must be reconciled before applying this migration.
- Added and ran `database/tests/active_session_constraint_smoke.sh` against a temporary PostgreSQL cluster; it verifies the uniqueness behavior in a transaction and rolls back every fixture row.
- Passive MQTT inbox now stores Base64 payload bytes, preserving binary and invalid-UTF-8 data without treating unverified payloads as machine state. Migration 003 upgrades existing databases; the smoke script checks the updated column contract.
- PostgreSQL 18 migration and least-privilege runtime grants applied successfully in a local WSL database.
- Migration 003 for Base64 MQTT payload storage is committed as a versioned SQL file but has not yet been applied to the existing WSL database; the current shell session has no PostgreSQL administrator authentication.
- Food catalogue API returns configured image URLs and approved recipe metadata; nullable estimated preparation seconds are covered by migration 002 and are displayed only when configured. A temporary catalog fixture verified the API payload shape and was removed after the run.
- API smoke path passed: first operator provisioning, password hashing/login, authenticated identity, password change, old-password rejection, food metadata response, fail-closed machine command endpoint, health response and logout.

These are local development environment results. They are not physical tablet, production broker, machine-simulator or machine-acceptance evidence. API test users and temporary catalog/MQTT payload fixtures were removed after their runs.

## Not verified or not implemented

- UI has not been exercised on the selected production tablet, touchscreen, portrait/landscape target or kiosk environment.
- Production Flutter secure storage still requires a configured Linux Secret Service provider; only WSL startup with GNOME Keyring has been exercised.
- The implementation currently uses provisional defaults of five failed attempts before a 15-minute lock and an eight-hour session. Product/security owners still need to approve the OD-06 policies.
- No real broker credentials or machine topics were available. MQTT protocol interpretation and live telemetry are not verified.
- Machine heartbeat freshness is not monitored because the machine heartbeat topic and freshness threshold are pending vendor confirmation.
- Machine command publishing is intentionally absent; no physical preparation can be started from this software build.
- There is no physical-machine or protocol-simulator acceptance run.
- Operations roles and machine-level user assignments, recipe authoring workflow, retention policy, remote API TLS deployment, password lockout policy and performance objectives remain pending requirements decisions.
