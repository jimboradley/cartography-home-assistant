#!/usr/bin/env bash
# Smoke-test first-run setup, legacy APP_PASSWORD migration, and password
# persistence across restarts. Requires Docker and curl.
set -euo pipefail

IMAGE="${1:?usage: $0 IMAGE [CONTAINER_NAME] [HOST_PORT]}"
NAME="${2:-cartography-smoke-$$}"
PORT="${3:-18080}"
READY_TIMEOUT="${READY_TIMEOUT:-120}"
WORK_DIR="$(mktemp -d)"
CONTAINERS=()

log() { printf '[smoke] %s\n' "$*"; }
fail() { printf '[smoke] FAIL: %s\n' "$*" >&2; exit 1; }
request() {
  local out
  out="$(curl --silent --show-error --max-time 15 "$@" 2>&1)" ||
    fail "request failed: ${out:-curl exited without output}"
  printf '%s\n' "$out"
}
cleanup() {
  local status=$? id
  for id in "${CONTAINERS[@]}"; do
    if [ "$status" -ne 0 ]; then log "Container logs for ${id:0:12}:"; docker logs "$id" 2>&1 || true; fi
    docker rm --force "$id" >/dev/null 2>&1 || true
  done
  rm -rf "$WORK_DIR"
  exit "$status"
}
trap cleanup EXIT

for dockerfile in cartography/Dockerfile cartography-test/Dockerfile; do
  grep -Fq 'http://127.0.0.1:${PORT}/health' "$dockerfile" || fail "$dockerfile lacks /health Docker health check"
  if grep -Fq '127.0.0.1:${PORT}/login' "$dockerfile"; then fail "$dockerfile still probes /login"; fi
done
for config in cartography/config.yaml cartography-test/config.yaml; do
  grep -Eq '^watchdog: .*\/health"$' "$config" || fail "$config watchdog does not use /health"
  if grep -Eq '^watchdog: .*\/login"$' "$config"; then fail "$config watchdog still uses /login"; fi
  if grep -Eq '^  APP_PASSWORD:' "$config"; then fail "$config still exposes APP_PASSWORD"; fi
done

STARTED_ID=""
start() {
  local name="$1" port="$2" data="$3" options="$4"
  mkdir -p "$data"
  STARTED_ID="$(docker run -d --name "$name" -p "127.0.0.1:${port}:8080" \
    -v "${data}:/data" -v "${options}:/data/options.json:ro" \
    --health-interval 2s --health-start-period 5s "$IMAGE")" ||
    fail "could not start $name"
  CONTAINERS+=("$STARTED_ID")
}
wait_healthy() {
  local id="$1" deadline=$((SECONDS + READY_TIMEOUT)) state
  while :; do
    state="$(docker inspect --format '{{.State.Status}} {{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' "$id")"
    [ "$state" = "running healthy" ] && return
    case "$state" in running\ *) ;; *) fail "container stopped: $state" ;; esac
    [ "$SECONDS" -lt "$deadline" ] || fail "container did not become healthy: $state"
    sleep 2
  done
}
check_health() {
  local url="$1" headers="$2" code
  code="$(request -D "$headers" -o /dev/null -w '%{http_code}' "$url/health")"
  [ "$code" = 200 ] || fail "GET /health returned $code"
  ! grep -Eiq '^Set-Cookie:.*session' "$headers" || fail "/health set a session cookie"
}
login_ok() {
  local url="$1" password="$2" cookies="$3" result code location
  : > "$cookies"
  result="$(request -o /dev/null -c "$cookies" --data-urlencode "password=$password" -w '%{http_code} %{redirect_url}\n' "$url/login")"
  read -r code location <<<"$result"
  case "$location" in */login*|"") fail "valid login redirected to '$location' (HTTP $code)" ;; esac
  grep -q $'\tsession\t' "$cookies" || fail "valid login did not set a session"
  result="$(request -L -o /dev/null -b "$cookies" -w '%{http_code} %{url_effective}\n' "$url/")"
  read -r code location <<<"$result"
  [ "$code" = 200 ] || fail "authenticated home returned $code"
  case "$location" in */login*|*/setup*) fail "authenticated home redirected to $location" ;; esac
}
login_bad() {
  local url="$1" password="$2" cookies="$3" result code location
  : > "$cookies"
  result="$(request -o /dev/null -c "$cookies" --data-urlencode "password=$password" -w '%{http_code} %{redirect_url}\n' "$url/login")"
  read -r code location <<<"$result"
  case "$location" in */login\?error=*) ;; *) fail "invalid password unexpectedly accepted (HTTP $code, '$location')" ;; esac
  ! grep -q 'session' "$cookies" || fail "invalid password set a session"
}
change_password() {
  local url="$1" cookies="$2" old="$3" new="$4" result code location
  result="$(request -b "$cookies" -c "$cookies" --data-urlencode "current_password=$old" \
    --data-urlencode "new_password=$new" --data-urlencode "confirm_password=$new" \
    -o /dev/null -w '%{http_code} %{redirect_url}\n' "$url/account/password")"
  read -r code location <<<"$result"
  case "$location" in *password_notice=changed*) ;; *) fail "password change failed: HTTP $code '$location'" ;; esac
}

# Fresh install must reach setup without a configured password.
FRESH_URL="http://127.0.0.1:$PORT"
FRESH_OPTIONS="$WORK_DIR/fresh-options.json"
FRESH_PASSWORD="ci-$(od -An -N12 -tx1 /dev/urandom | tr -d ' \n')"
FRESH_NEW="ci-new-$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')"
STALE="ci-stale-$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')"
FRESH_COOKIES="$WORK_DIR/fresh-cookies.txt"
printf '{"MULTI_USER":"false","ADMIN_USER":"admin","DEFAULT_LANG":"en"}\n' > "$FRESH_OPTIONS"
chmod 644 "$FRESH_OPTIONS"
log "Testing fresh-install first-run setup"
start "$NAME-fresh" "$PORT" "$WORK_DIR/fresh-data" "$FRESH_OPTIONS"
FRESH_ID="$STARTED_ID"
wait_healthy "$FRESH_ID"
check_health "$FRESH_URL" "$WORK_DIR/fresh-headers"
result="$(request -o /dev/null -w '%{http_code} %{redirect_url}\n' "$FRESH_URL/login")"
read -r code location <<<"$result"
case "$location" in */setup) ;; *) fail "fresh /login redirected to '$location', expected /setup" ;; esac
code="$(request -o /dev/null -w '%{http_code}' "$FRESH_URL/setup")"
[ "$code" = 200 ] || fail "GET /setup returned $code"
result="$(request -o /dev/null -c "$FRESH_COOKIES" --data-urlencode "password=$FRESH_PASSWORD" \
  --data-urlencode "confirm_password=$FRESH_PASSWORD" -w '%{http_code} %{redirect_url}\n' "$FRESH_URL/setup")"
read -r code location <<<"$result"
case "$location" in */|"$FRESH_URL"/) ;; *) fail "setup redirected to '$location'" ;; esac
grep -q $'\tsession\t' "$FRESH_COOKIES" || fail "setup did not sign in"
login_ok "$FRESH_URL" "$FRESH_PASSWORD" "$FRESH_COOKIES"
change_password "$FRESH_URL" "$FRESH_COOKIES" "$FRESH_PASSWORD" "$FRESH_NEW"
# A stale legacy value must never overwrite the database credential.
printf '{"APP_PASSWORD":"%s","MULTI_USER":"false","ADMIN_USER":"admin","DEFAULT_LANG":"en"}\n' "$STALE" > "$FRESH_OPTIONS"
docker stop "$FRESH_ID" >/dev/null
docker start "$FRESH_ID" >/dev/null
wait_healthy "$FRESH_ID"
login_bad "$FRESH_URL" "$FRESH_PASSWORD" "$WORK_DIR/fresh-old-cookies"
login_ok "$FRESH_URL" "$FRESH_NEW" "$WORK_DIR/fresh-new-cookies"
log "Fresh setup and password persistence passed"

# Existing single-user installs still carry APP_PASSWORD in old options.json;
# upstream must migrate it once, then prefer the database value thereafter.
LEGACY_PORT=$((PORT + 1))
LEGACY_URL="http://127.0.0.1:$LEGACY_PORT"
LEGACY_OPTIONS="$WORK_DIR/legacy-options.json"
LEGACY_PASSWORD="ci-legacy-$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')"
LEGACY_NEW="ci-migrated-$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')"
LEGACY_STALE="ci-replaced-$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')"
LEGACY_COOKIES="$WORK_DIR/legacy-cookies.txt"
printf '{"APP_PASSWORD":"%s","MULTI_USER":"false","ADMIN_USER":"admin","DEFAULT_LANG":"en"}\n' "$LEGACY_PASSWORD" > "$LEGACY_OPTIONS"
chmod 644 "$LEGACY_OPTIONS"
log "Testing legacy APP_PASSWORD migration"
start "$NAME-legacy" "$LEGACY_PORT" "$WORK_DIR/legacy-data" "$LEGACY_OPTIONS"
LEGACY_ID="$STARTED_ID"
wait_healthy "$LEGACY_ID"
check_health "$LEGACY_URL" "$WORK_DIR/legacy-headers"
code="$(request -o /dev/null -w '%{http_code}' "$LEGACY_URL/login")"
[ "$code" = 200 ] || fail "legacy /login returned $code, expected 200 after migration"
login_ok "$LEGACY_URL" "$LEGACY_PASSWORD" "$LEGACY_COOKIES"
change_password "$LEGACY_URL" "$LEGACY_COOKIES" "$LEGACY_PASSWORD" "$LEGACY_NEW"
printf '{"APP_PASSWORD":"%s","MULTI_USER":"false","ADMIN_USER":"admin","DEFAULT_LANG":"en"}\n' "$LEGACY_STALE" > "$LEGACY_OPTIONS"
docker stop "$LEGACY_ID" >/dev/null
docker start "$LEGACY_ID" >/dev/null
wait_healthy "$LEGACY_ID"
login_bad "$LEGACY_URL" "$LEGACY_PASSWORD" "$WORK_DIR/legacy-old-cookies"
login_ok "$LEGACY_URL" "$LEGACY_NEW" "$WORK_DIR/legacy-new-cookies"
log "Legacy migration and subsequent password change passed"

for id in "$FRESH_ID" "$LEGACY_ID"; do
  docker stop --time 10 "$id" >/dev/null
  [ "$(docker inspect --format '{{.State.Running}}' "$id")" = false ] || fail "container did not stop"
  [ "$(docker inspect --format '{{.State.OOMKilled}}' "$id")" = false ] || fail "container was OOM-killed"
  if docker logs "$id" 2>&1 | grep -Eq '^panic:|^goroutine [0-9]+ '; then fail "container logs contain a Go panic"; fi
done
log "All first-run, migration, persistence, health, and shutdown checks passed for $IMAGE"
