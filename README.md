# Food Making Machine System

Flutter Linux touchscreen client, modular C API service, PostgreSQL storage and optional passive MQTT ingestion. This project is based on Food_Making_Machine_System_Requirements_Specification.md and the supplied master prompt.

## Current capability

- Authenticated operator login, logout, password change, session expiration and role-based read permissions.
- Responsive dashboard, machine list/search/selection, food catalogue/search/category filter, preparation review, live-session status, searchable/filterable/paged history, events and settings.
- C API with parameterized PostgreSQL queries, PBKDF2-HMAC-SHA256 password hashes, random opaque session tokens stored by digest, backend authorization and audit storage.
- PostgreSQL migration and restricted runtime grants.
- Optional MQTT TLS connection and explicit passive topic subscriptions. Incoming messages are stored as opaque observations only.
- Linux service and setup documentation.

## Safety and pending machine integration

The supplied documents do not identify the machine model, supported operations, topic contract, payload schema, safety interlocks or operating limits. No default recipe, telemetry, current machine state or sample records are fabricated. Physical command publishing is not implemented, and no machine-control permission is seeded. The UI keeps start, pause, resume, stop and reset unavailable. Passive MQTT messages do not drive the status display.

To enable real operation, supply the machine/vendor protocol and safety approval identified as OD-01 through OD-03, then implement and validate the machine adapter and simulator/device acceptance suite described in docs/open_decisions.md and docs/mqtt_protocol.md.

Use [the hardware integration intake](docs/hardware_integration_intake.md) to collect the required manufacturer and safety-authority information.

## Quick start

Requires Ubuntu/Linux for the C backend and Linux desktop build. Set a unique POSTGRES_PASSWORD in a local .env file copied from .env.example, then start PostgreSQL:

    docker compose up -d postgres

Build the C service:

    make -C c_backend

After a Linux backend build, create the versioned server package with `deploy/package-backend-linux.sh`. The archive includes the systemd unit, environment template, SQL migrations and runtime grants.

Create the restricted database runtime role, run database migrations and apply the runtime grants as described in docs/operations.md. Configure FM_DATABASE_URL through a protected environment. Create the first operator interactively:

    FM_DATABASE_URL="$FM_DATABASE_URL" c_backend/build/food-machine-backend --create-user operator

Run the backend:

    FM_DATABASE_URL="$FM_DATABASE_URL" c_backend/build/food-machine-backend

Build or run the Linux tablet app:

    cd food_machine_app
    flutter pub get
    flutter run -d linux --dart-define=FOOD_MACHINE_API=http://127.0.0.1:8080/api/v1

Create a versioned client release archive after building:

    deploy/package-linux.sh

The archive is written to `dist/` and contains the Flutter bundle plus a launcher and install notes. It does not include the backend, PostgreSQL or MQTT broker.

Full dependency, migration, broker and systemd instructions are in docs/operations.md. The backend binds to loopback by default and has no built-in TLS; do not expose it to a remote tablet without a reviewed TLS and network deployment.

## Verification performed during this implementation

- Flutter format/analyze and widget/theme tests; see the current build status in docs/implementation_status.md.
- C backend compiled with GCC and the configured Linux libraries.
- PostgreSQL migration and restricted runtime grant scripts applied to a local Ubuntu WSL database.
- API smoke path exercised operator creation, login, identity lookup, password change, rejection of the old password, logout, database health and fail-closed machine control.
- Flutter Linux release bundle built in Ubuntu WSL. This does not verify the selected physical tablet, touchscreen or Secret Service setup.
