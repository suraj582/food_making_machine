# Development and operations

## Local database

From the repository root, copy .env.example to .env and replace the value with a unique random password. Then start PostgreSQL:

    docker compose up -d postgres

The migration runs automatically for a fresh volume. Existing volumes require applying migrations explicitly. Keep .env out of version control.

Create the restricted backend login and apply its grants:

    docker compose exec postgres createuser --username food_machine --login --pwprompt food_machine_app
    docker compose exec postgres psql --username food_machine --dbname food_machine -v ON_ERROR_STOP=1 -f /opt/food_machine_database/grant_runtime.sql

The first command prompts for the runtime database password. Store that secret in the protected service environment. Set FM_DATABASE_URL to use food_machine_app; reserve the compose owner account for migrations and administration.

## Build and bootstrap C backend

On Ubuntu 24.04 or compatible Linux, install:

    sudo apt-get install build-essential pkg-config libmicrohttpd-dev libpq-dev libmosquitto-dev libjansson-dev libssl-dev

Set `FM_DATABASE_ADMIN_URL` to a protected connection string for the database owner/migration role. For a database not initialized by the development Compose stack, apply all migrations in order:

    psql "$FM_DATABASE_ADMIN_URL" -v ON_ERROR_STOP=1 -f database/migrations/001_initial.sql
    psql "$FM_DATABASE_ADMIN_URL" -v ON_ERROR_STOP=1 -f database/migrations/002_recipe_preparation_time.sql
    psql "$FM_DATABASE_ADMIN_URL" -v ON_ERROR_STOP=1 -f database/migrations/003_mqtt_inbox_binary_payload.sql
    psql "$FM_DATABASE_ADMIN_URL" -v ON_ERROR_STOP=1 -f database/migrations/004_one_active_preparation_per_machine.sql
    psql "$FM_DATABASE_ADMIN_URL" -v ON_ERROR_STOP=1 -f database/migrations/005_admin_role.sql

Create a restricted login named food_machine_app with a password managed by the database secret store, then apply the runtime grants. Keep the migration owner credential separate from the backend's connection string:

    psql "$FM_DATABASE_ADMIN_URL" -v ON_ERROR_STOP=1 -f database/grant_runtime.sql

The local integration run may use peer authentication with a matching Linux/database role instead.

Build and create the first operator account interactively. The password is entered without echo, must be at least 12 characters, is PBKDF2-HMAC-SHA256 hashed, and is never written to source or logs:

    make -C c_backend
    FM_DATABASE_URL="$FM_DATABASE_URL" c_backend/build/food-machine-backend --create-user operator

Pass `admin` as the optional final argument to provision an administrator: `--create-user admin-user admin`. Admin includes all implemented non-control application permissions; `machine:control` remains disabled pending hardware approval.

Run the service:

    FM_DATABASE_URL="$FM_DATABASE_URL" c_backend/build/food-machine-backend

It listens on 127.0.0.1:8080 by default. Set FM_HTTP_PORT to change the port. FM_BIND_ADDRESS accepts only IPv4 loopback addresses while this service has no built-in TLS. A same-host reverse proxy may terminate TLS and connect to the loopback listener.

To create a versioned Linux backend package after building:

    deploy/package-backend-linux.sh

The archive includes the backend binary, systemd unit, runtime environment template, grants and migrations. Review its `INSTALL.txt` and replace the example runtime database connection string before installation.

## Flutter app

Install Flutter Linux desktop build dependencies for the chosen distribution, including GTK, CMake, Ninja, Clang/pkg-config and libsecret development/runtime support. Ensure the target user has a working Secret Service provider for flutter_secure_storage. Launch the tablet app inside that user's logged-in desktop session after the keyring/Secret Service is available; do not run the GUI from the backend's system service session.

    cd food_machine_app
    flutter pub get
    flutter run -d linux --dart-define=FOOD_MACHINE_API=http://127.0.0.1:8080/api/v1

For a local visual preview only, seed sample data and add `--dart-define=FOOD_MACHINE_DEMO_MODE=true`. The sample machines, menu, preparation history, and events are labeled DEMO ONLY and contain no live telemetry. The seed is idempotent. Do not apply it to production:

    psql "$FM_DATABASE_ADMIN_URL" -v ON_ERROR_STOP=1 -f database/demo/seed_demo.sql

For a build artifact:

    flutter build linux --release --dart-define=FOOD_MACHINE_API=http://127.0.0.1:8080/api/v1

To create a versioned Linux client archive from the built bundle:

    deploy/package-linux.sh

Extract the archive on the target Linux system and run `./run-food-machine.sh`. Validate GTK and Secret Service runtime dependencies on the selected tablet distribution before deployment. The archive contains only the client.

Linux runtime and touchscreen acceptance still must be performed on the selected tablet/distribution. A Windows Flutter build is not Linux evidence.

## Optional MQTT broker

MQTT is not required for login, catalog and history UI. Broker details and protocol topics are pending vendor confirmation. If a local development broker is provisioned, set the C backend MQTT environment variables only from a protected service environment. Use a non-anonymous account and least-privilege topic ACL. The included compose profile binds the development listener to host loopback only.

## systemd

Install the binary as /opt/food-machine/bin/food-machine-backend and the unit from deploy/food-machine-backend.service. Store environment variables in /etc/food-machine/backend.env, owned by root and mode 0600. Create a dedicated unprivileged food-machine service account. The unit provisions `/var/lib/food-machine` as its writable state directory and restricts capabilities, address families and kernel access; keep its executable and configuration paths read-only to the service account.

## Backup and restore

The production database owner must choose backup retention, RPO and RTO. Use the protected database-owner/migration connection (`FM_DATABASE_ADMIN_URL`), not the restricted backend runtime connection, for full backups and restores. A basic logical backup is:

    pg_dump --format=custom --file=food_machine.dump "$FM_DATABASE_ADMIN_URL"

Restore into a separate target for validation:

    createdb --username=<database_owner> food_machine_restore_check
    pg_restore --username=<database_owner> --dbname=food_machine_restore_check food_machine.dump

Replace `<database_owner>` with the owner role used in the protected `FM_DATABASE_ADMIN_URL` connection. For a remote or credential-managed database, pass its protected owner connection target explicitly; do not place credentials in shell history or command output. Validate that the restored schema and required records are present before relying on the backup.

Protect backups as sensitive data. Include access control, encryption at rest and periodic restore checks in the operations runbook before production.
