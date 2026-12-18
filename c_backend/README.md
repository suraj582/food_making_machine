# C backend

The backend provides a C HTTP API, PostgreSQL sessions and persistence, parameterized SQL, PBKDF2 password hashes, role/permission checks, structured logs and optional passive MQTT subscriptions. Flutter accesses the backend only; broker credentials are not used by the tablet app.

This build does not send machine commands. The machine protocol, schema, supported operations, safety interlocks and approval are pending. MQTT subscriptions are passive and require an explicit topic list from the approved vendor specification; messages are stored as unparsed inbox records and do not drive machine state.

See the root README for API setup and account provisioning. Build dependencies are GCC, pkg-config, libmicrohttpd, libpq, libmosquitto, jansson and OpenSSL development headers.

On Linux with Mosquitto tools installed, run `tests/mqtt_inbox_smoke.sh` with `FM_DATABASE_URL`, `FM_DATABASE_ADMIN_URL`, and `FM_BACKEND` set to verify a temporary loopback broker connection and passive inbox persistence. The test uses a unique topic and payload, allows anonymous access only on its isolated loopback broker, and removes its test inbox row during cleanup. It does not verify a machine protocol or production broker security.

Run `tests/api_smoke.sh` against a disposable test database and a running backend. Set `FM_DATABASE_URL` to the restricted runtime role, `FM_DATABASE_ADMIN_URL` to the protected owner role for targeted cleanup, and `FM_BACKEND` to the compiled executable. The script provisions a uniquely named validation operator and removes only that user's sessions, audit rows and account when it exits.
