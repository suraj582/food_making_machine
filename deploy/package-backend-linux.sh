#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
binary="$repo_root/c_backend/build/food-machine-backend"
version="$(sed -n 's/^version:[[:space:]]*//p' "$repo_root/food_machine_app/pubspec.yaml" | head -n 1 | cut -d+ -f1)"
architecture="$(uname -m)"
dist_dir="${FOOD_MACHINE_DIST_DIR:-$repo_root/dist}"
archive="$dist_dir/food-machine-backend-linux-$architecture-$version.tar.gz"

if [[ -z "$version" ]]; then
  printf 'Could not read the app version from pubspec.yaml.\n' >&2
  exit 1
fi
if [[ ! -x "$binary" ]]; then
  printf 'Backend binary missing; build it with make -C c_backend first.\n' >&2
  exit 1
fi
command -v tar >/dev/null || { printf 'tar is required.\n' >&2; exit 1; }

mkdir -p "$dist_dir"
stage_dir="$(mktemp -d "${TMPDIR:-/tmp}/food-machine-backend-package.XXXXXX")"
cleanup() {
  case "$stage_dir" in
    "${TMPDIR:-/tmp}"/food-machine-backend-package.*) rm -rf -- "$stage_dir" ;;
    *) printf 'Refusing to remove unexpected staging path: %s\n' "$stage_dir" >&2; return 1 ;;
  esac
}
trap cleanup EXIT

package_name="food-machine-backend-linux-$architecture-$version"
package_dir="$stage_dir/$package_name"
mkdir -p "$package_dir/bin" "$package_dir/systemd" "$package_dir/database/migrations" "$package_dir/config"
install -m 0755 "$binary" "$package_dir/bin/food-machine-backend"
install -m 0644 "$repo_root/deploy/food-machine-backend.service" "$package_dir/systemd/food-machine-backend.service"
cp -a "$repo_root/database/migrations/." "$package_dir/database/migrations/"
install -m 0644 "$repo_root/database/grant_runtime.sql" "$package_dir/database/grant_runtime.sql"
cat >"$package_dir/config/backend.env.example" <<'EOF'
# Replace the placeholder with a protected PostgreSQL runtime-role connection string.
FM_DATABASE_URL=postgresql://food_machine_app:REPLACE_WITH_SECRET@127.0.0.1:5432/food_machine
FM_HTTP_PORT=8080

# MQTT remains optional until the machine vendor contract is approved.
# Configure all of these only from a protected service environment:
# FM_MQTT_HOST=
# FM_MQTT_PORT=8883
# FM_MQTT_TLS=true
# FM_MQTT_USERNAME=
# FM_MQTT_PASSWORD=
# FM_MQTT_CA_CERT=
# FM_MQTT_SUBSCRIBE_TOPICS=
EOF
cat >"$package_dir/INSTALL.txt" <<EOF
Food Machine C backend $version ($architecture)

Prerequisites: PostgreSQL, systemd, and the runtime libraries for
libmicrohttpd, libpq, libmosquitto, jansson, OpenSSL and pthreads.

1. Build a database and apply each SQL file in database/migrations in numeric
   order with the database owner account. Create a restricted
   food_machine_app role and apply database/grant_runtime.sql.
2. Create a locked service account and group named food-machine.
3. Install bin/food-machine-backend at
   /opt/food-machine/bin/food-machine-backend with root ownership and mode 0755.
4. Install config/backend.env.example as
   /etc/food-machine/backend.env, set FM_DATABASE_URL to the runtime account's
   connection string, and keep the file root-owned with mode 0600. Do not put
   migration credentials in this file.
5. Install systemd/food-machine-backend.service in /etc/systemd/system/,
   reload systemd, then enable and start food-machine-backend.service.

The backend binds only to IPv4 loopback and has no built-in TLS. The tablet
client can use HTTP on the same host. Remote deployment needs a separately
reviewed TLS and trust design. MQTT settings are optional; use approved broker
credentials, TLS, topics and ACLs. Physical machine commands remain disabled
until vendor protocol and safety approval are available.
EOF

tar -C "$stage_dir" -czf "$archive" "$package_name"
printf 'Created %s\n' "$archive"
