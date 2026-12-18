#!/usr/bin/env bash
set -euo pipefail

: "${FM_DATABASE_URL:?Set FM_DATABASE_URL to the restricted test database connection}"
: "${FM_DATABASE_ADMIN_URL:?Set FM_DATABASE_ADMIN_URL for cleanup of the temporary inbox row}"
: "${FM_BACKEND:?Set FM_BACKEND to the compiled backend binary}"

for tool in mosquitto mosquitto_pub psql python3 openssl setsid; do
  command -v "$tool" >/dev/null || { printf 'Missing required test tool: %s\n' "$tool" >&2; exit 1; }
done
if [[ -n "${FM_BACKEND_RUN_AS_USER:-}" || -n "${FM_DATABASE_ADMIN_RUN_AS_USER:-}" ]]; then
  command -v runuser >/dev/null || { printf 'Missing required test tool: runuser\n' >&2; exit 1; }
fi

TEST_ID="$(openssl rand -hex 12)"
TOPIC="foodmachine/validation/$TEST_ID/probe"
TEST_PAYLOAD="{\"probe\":\"$TEST_ID\",\"status\":\"SIMULATOR_ONLY\"}"
PAYLOAD_BASE64="$(printf '%s' "$TEST_PAYLOAD" | openssl base64 -A)"
TEMP_DIR="$(mktemp -d)"
BROKER_PID=""
BACKEND_PID=""

cleanup() {
  local status=$?
  trap - EXIT
  if [[ -n "$BACKEND_PID" ]]; then
    kill -TERM -- "-$BACKEND_PID" 2>/dev/null || kill "$BACKEND_PID" 2>/dev/null || true
    wait "$BACKEND_PID" 2>/dev/null || true
  fi
  if [[ -n "$BROKER_PID" ]]; then
    kill -TERM -- "-$BROKER_PID" 2>/dev/null || kill "$BROKER_PID" 2>/dev/null || true
    wait "$BROKER_PID" 2>/dev/null || true
  fi
  admin_psql --set=ON_ERROR_STOP=1 --quiet \
    --command "DELETE FROM machine_message_inbox WHERE source_topic='$TOPIC' AND payload_base64='$PAYLOAD_BASE64';" \
    >/dev/null 2>&1 || true
  rm -f "$TEMP_DIR/mosquitto.conf" "$TEMP_DIR/broker.log" "$TEMP_DIR/backend.log"
  rmdir "$TEMP_DIR" 2>/dev/null || true
  exit "$status"
}
trap cleanup EXIT

admin_psql() {
  if [[ -n "${FM_DATABASE_ADMIN_RUN_AS_USER:-}" ]]; then
    runuser -u "$FM_DATABASE_ADMIN_RUN_AS_USER" -- psql "$FM_DATABASE_ADMIN_URL" "$@"
  else
    psql "$FM_DATABASE_ADMIN_URL" "$@"
  fi
}

read -r MQTT_PORT HTTP_PORT < <(python3 -c '
import socket
ports=[]
for _ in range(2):
    sock=socket.socket()
    sock.bind(("127.0.0.1", 0))
    ports.append(sock.getsockname()[1])
    sock.close()
print(*ports)
')

cat >"$TEMP_DIR/mosquitto.conf" <<EOF
listener $MQTT_PORT 127.0.0.1
allow_anonymous true
persistence false
EOF

setsid mosquitto -c "$TEMP_DIR/mosquitto.conf" >"$TEMP_DIR/broker.log" 2>&1 &
BROKER_PID=$!

if [[ -n "${FM_BACKEND_RUN_AS_USER:-}" ]]; then
  setsid runuser -u "$FM_BACKEND_RUN_AS_USER" -- env \
    FM_DATABASE_URL="$FM_DATABASE_URL" \
    FM_HTTP_PORT="$HTTP_PORT" \
    FM_MQTT_HOST=127.0.0.1 \
    FM_MQTT_PORT="$MQTT_PORT" \
    FM_MQTT_TLS=false \
    FM_MQTT_ALLOW_PLAINTEXT_LOCAL=true \
    FM_MQTT_SUBSCRIBE_TOPICS="foodmachine/validation/$TEST_ID/#" \
    FM_MQTT_CLIENT_ID="validation-$TEST_ID" \
    "$FM_BACKEND" >"$TEMP_DIR/backend.log" 2>&1 &
else
  setsid env \
    FM_DATABASE_URL="$FM_DATABASE_URL" \
    FM_HTTP_PORT="$HTTP_PORT" \
    FM_MQTT_HOST=127.0.0.1 \
    FM_MQTT_PORT="$MQTT_PORT" \
    FM_MQTT_TLS=false \
    FM_MQTT_ALLOW_PLAINTEXT_LOCAL=true \
    FM_MQTT_SUBSCRIBE_TOPICS="foodmachine/validation/$TEST_ID/#" \
    FM_MQTT_CLIENT_ID="validation-$TEST_ID" \
    "$FM_BACKEND" >"$TEMP_DIR/backend.log" 2>&1 &
fi
BACKEND_PID=$!

connected=false
for _ in $(seq 1 50); do
  if grep -q '"event":"mqtt_connection","state":"connected"' "$TEMP_DIR/backend.log"; then
    connected=true
    break
  fi
  if ! kill -0 "$BACKEND_PID" 2>/dev/null; then
    cat "$TEMP_DIR/backend.log" >&2
    exit 1
  fi
  sleep 0.1
done
if [[ "$connected" != true ]]; then
  cat "$TEMP_DIR/backend.log" >&2
  printf 'Backend did not connect to the temporary broker.\n' >&2
  exit 1
fi

mosquitto_pub -h 127.0.0.1 -p "$MQTT_PORT" -t "$TOPIC" -q 1 \
  -m "$TEST_PAYLOAD"

persisted=false
for _ in $(seq 1 50); do
  found="$(admin_psql --tuples-only --no-align --quiet \
    --command "SELECT 1 FROM machine_message_inbox WHERE source_topic='$TOPIC' AND payload_base64='$PAYLOAD_BASE64' LIMIT 1;")"
  if [[ "$found" == 1 ]]; then
    persisted=true
    break
  fi
  sleep 0.1
done
if [[ "$persisted" != true ]]; then
  cat "$TEMP_DIR/backend.log" >&2
  printf 'Test MQTT payload did not reach the PostgreSQL inbox.\n' >&2
  exit 1
fi

printf 'Local MQTT connection and passive inbox persistence: passed\n'
