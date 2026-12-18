#!/usr/bin/env bash
set -euo pipefail

: "${FM_DATABASE_URL:?Set FM_DATABASE_URL to the local test database}"
: "${FM_DATABASE_ADMIN_URL:?Set FM_DATABASE_ADMIN_URL for cleanup of the temporary validation user}"
: "${FM_BACKEND:?Set FM_BACKEND to the compiled backend binary}"
FM_BASE_URL="${FM_TEST_BASE_URL:-http://127.0.0.1:8080/api/v1}"
FM_TEST_USER="validation_$(openssl rand -hex 4)"
FM_TEST_PASSWORD="$(openssl rand -hex 20)"
FM_NEW_PASSWORD="$(openssl rand -hex 20)"
FM_LOG="$(mktemp)"
cleanup() {
  local status=$?
  trap - EXIT
  psql "$FM_DATABASE_ADMIN_URL" --set=ON_ERROR_STOP=1 \
    --command "DELETE FROM audit_logs WHERE user_id=(SELECT id FROM users WHERE username='$FM_TEST_USER'); DELETE FROM users WHERE username='$FM_TEST_USER';" \
    >/dev/null
  rm -f "$FM_LOG"
  exit "$status"
}
trap cleanup EXIT
export FM_TEST_PASSWORD FM_NEW_PASSWORD FM_TEST_USER
FM_ANON_STATUS="$(curl --silent --output /dev/null --write-out '%{http_code}' "$FM_BASE_URL/machines")"
test "$FM_ANON_STATUS" = "401"
FM_STALE_STATUS="$(curl --silent --output /dev/null --write-out '%{http_code}' -H 'Authorization: Bearer 0000000000000000000000000000000000000000000000000000000000000000' "$FM_BASE_URL/machines")"
test "$FM_STALE_STATUS" = "401"
echo "unauthenticated and invalid-session status handling: passed"
printf '%s\n%s\n' "$FM_TEST_PASSWORD" "$FM_TEST_PASSWORD" |
  "$FM_BACKEND" --create-user-stdin "$FM_TEST_USER" >"$FM_LOG"
grep -q 'Operator account created' "$FM_LOG"

FM_LOGIN_BODY="$(python3 -c 'import json,os; print(json.dumps({"username":os.environ["FM_TEST_USER"],"password":os.environ["FM_TEST_PASSWORD"]}))')"
FM_LOGIN="$(curl --fail --silent --show-error -H 'Content-Type: application/json' -d "$FM_LOGIN_BODY" "$FM_BASE_URL/auth/login")"
FM_TOKEN="$(printf '%s' "$FM_LOGIN" | python3 -c 'import json,sys; print(json.load(sys.stdin)["token"])')"

FM_CHANGE_BODY="$(python3 -c 'import json,os; print(json.dumps({"current_password":os.environ["FM_TEST_PASSWORD"],"new_password":os.environ["FM_NEW_PASSWORD"]}))')"
curl --fail --silent --show-error -H "Authorization: Bearer $FM_TOKEN" -H 'Content-Type: application/json' -d "$FM_CHANGE_BODY" "$FM_BASE_URL/auth/change-password" >/dev/null
FM_OLD_STATUS="$(curl --silent --output /dev/null --write-out '%{http_code}' -H 'Content-Type: application/json' -d "$FM_LOGIN_BODY" "$FM_BASE_URL/auth/login")"
test "$FM_OLD_STATUS" = "401"
FM_LOGIN_BODY="$(python3 -c 'import json,os; print(json.dumps({"username":os.environ["FM_TEST_USER"],"password":os.environ["FM_NEW_PASSWORD"]}))')"
FM_LOGIN="$(curl --fail --silent --show-error -H 'Content-Type: application/json' -d "$FM_LOGIN_BODY" "$FM_BASE_URL/auth/login")"
FM_TOKEN="$(printf '%s' "$FM_LOGIN" | python3 -c 'import json,sys; print(json.load(sys.stdin)["token"])')"
FM_ME="$(curl --fail --silent --show-error -H "Authorization: Bearer $FM_TOKEN" "$FM_BASE_URL/auth/me")"
printf '%s' "$FM_ME" | python3 -c 'import json,os,sys; user=json.load(sys.stdin)["user"]; assert user["username"]==os.environ["FM_TEST_USER"]; print("login and authenticated identity: passed")'
echo "password change and old-password rejection: passed"

for FM_PATH in /machines /foods /preparations/active '/preparations?limit=50&offset=0' /events; do
  FM_DATA="$(curl --fail --silent --show-error -H "Authorization: Bearer $FM_TOKEN" "$FM_BASE_URL$FM_PATH")"
  printf '%s' "$FM_DATA" | python3 -c 'import json,sys; assert isinstance(json.load(sys.stdin)["items"],list)'
  if [[ "$FM_PATH" == "/foods" ]]; then
    printf '%s' "$FM_DATA" | python3 -c 'import json,sys; items=json.load(sys.stdin)["items"]; assert all({"image_url","available","recipes"}.issubset(item) and isinstance(item["recipes"],list) for item in items); assert all({"recipe_id","machine_id","estimated_preparation_seconds"}.issubset(recipe) for item in items for recipe in item["recipes"]); print("food image and approved recipe metadata: passed")'
  fi
done
echo "authorized read endpoints: passed"

FM_CONTROL_STATUS="$(curl --silent --output /dev/null --write-out '%{http_code}' -H "Authorization: Bearer $FM_TOKEN" -X POST "$FM_BASE_URL/commands")"
test "$FM_CONTROL_STATUS" = "403"
FM_HEALTH="$(curl --fail --silent --show-error "$FM_BASE_URL/health")"
printf '%s' "$FM_HEALTH" | python3 -c 'import json,sys; data=json.load(sys.stdin); assert data["control_enabled"] is False; assert data["machine"]=="unknown"; print("health and fail-closed command boundary: passed")'

curl --fail --silent --show-error -H "Authorization: Bearer $FM_TOKEN" -X POST "$FM_BASE_URL/auth/logout" >/dev/null
echo "logout: passed"
