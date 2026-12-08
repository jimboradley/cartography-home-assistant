#!/usr/bin/env bash
# Start a built Cartography add-on image the way the Home Assistant Supervisor
# does (add-on options in /data/options.json, image ENTRYPOINT run.sh) and check
# that it becomes healthy, rejects unauthenticated access, accepts valid
# credentials and stops on SIGTERM. Needs only Docker and curl; no Home
# Assistant installation is involved.
#
# Usage: scripts/smoke-test-addon.sh IMAGE [CONTAINER_NAME] [HOST_PORT]
#
# Environment:
#   READY_TIMEOUT  seconds to wait for the container to become healthy (default 120)
#
# The container and its temporary options file are always removed on exit, and
# the container logs are printed when any check fails.

set -euo pipefail

IMAGE="${1:?usage: $0 IMAGE [CONTAINER_NAME] [HOST_PORT]}"
NAME="${2:-cartography-smoke-$$}"
PORT="${3:-18080}"
READY_TIMEOUT="${READY_TIMEOUT:-120}"
BASE_URL="http://127.0.0.1:${PORT}"

# Disposable CI-only credentials. The password is generated per run and never
# printed, so it cannot be confused with (or leak) a real one.
ADMIN_USER="ci-admin"
APP_PASSWORD="ci-$(od -An -N12 -tx1 /dev/urandom | tr -d ' \n')"

WORK_DIR="$(mktemp -d)"
DATA_DIR="$WORK_DIR/data"
mkdir -p "$DATA_DIR"
COOKIES="${WORK_DIR}/cookies.txt"
# ID of the container this run started. Cleanup only ever touches this ID, so a
# pre-existing container that happens to share NAME is never logged or removed.
CONTAINER_ID=""

# Keep both add-on definitions aligned with the upstream health contract.
for dockerfile in cartography/Dockerfile cartography-test/Dockerfile; do
  grep -Fq 'http://127.0.0.1:${PORT}/health' "$dockerfile" ||
    fail "${dockerfile} does not use /health for its Docker health check"
  if grep -Fq '127.0.0.1:${PORT}/login' "$dockerfile"; then
    fail "${dockerfile} still probes /login for its Docker health check"
  fi
done
for config in cartography/config.yaml cartography-test/config.yaml; do
  grep -Eq '^watchdog: .*\/health" '[smoke] %s\n' "$*"; }
fail() { printf '[smoke] FAIL: %s\n' "$*" >&2; exit 1; }

# Run curl against the app; report a FAIL (rather than exiting with curl's bare
# status) when the request itself fails, e.g. the connection is refused.
request() {
  local out
  out="$(curl --silent --show-error --max-time 15 "$@" 2>&1)" ||
    fail "request to the app failed: ${out:-curl exited without output}"
  printf '%s\n' "$out"
}

cleanup() {
  local status=$?
  if [ -n "$CONTAINER_ID" ]; then
    if [ "$status" -ne 0 ]; then
      log "Container logs for ${NAME} (${CONTAINER_ID:0:12}):"
      docker logs "$CONTAINER_ID" 2>&1 || true
    fi
    docker rm --force "$CONTAINER_ID" >/dev/null 2>&1 || true
  fi
  rm -rf "$WORK_DIR"
  exit "$status"
}
trap cleanup EXIT

# Same shape as the options the Supervisor writes from the add-on's config.yaml.
printf '{"APP_PASSWORD":"%s","MULTI_USER":"true","ADMIN_USER":"%s","DEFAULT_LANG":"en"}\n' \
  "$APP_PASSWORD" "$ADMIN_USER" > "${WORK_DIR}/options.json"
chmod 644 "${WORK_DIR}/options.json"

log "Starting ${IMAGE} as ${NAME} on ${BASE_URL}"
# The image's own HEALTHCHECK command is kept; only its interval is shortened
# so readiness is detected quickly.
CONTAINER_ID="$(docker run --detach \
  --name "$NAME" \
  --publish "127.0.0.1:${PORT}:8080" \
  --volume "${DATA_DIR}:/data" \
  --volume "${WORK_DIR}/options.json:/data/options.json:ro" \
  --health-interval 2s \
  --health-start-period 5s \
  "$IMAGE")" || fail "docker run failed (is the name ${NAME} or port ${PORT} already in use?)"

# --- Readiness ---------------------------------------------------------------
deadline=$((SECONDS + READY_TIMEOUT))
while :; do
  state="$(docker inspect --format '{{.State.Status}} {{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' "$CONTAINER_ID")"
  case "$state" in
    "running healthy") break ;;
    running\ *) ;;
    *) fail "container is not running (state: ${state})" ;;
  esac
  if [ "$SECONDS" -ge "$deadline" ]; then
    fail "container did not become healthy within ${READY_TIMEOUT}s (state: ${state})"
  fi
  sleep 2
done
log "Container is running and healthy"

health_headers="${WORK_DIR}/health-headers.txt"
code="$(request --dump-header "$health_headers" --output /dev/null --write-out '%{http_code}' "$BASE_URL/health")"
[ "$code" = "200" ] || fail "GET /health returned ${code}, expected 200"
if grep -Eiq '^Set-Cookie:.*session' "$health_headers"; then
  fail "GET /health unexpectedly set a session cookie"
fi
log "GET /health -> 200 without a session cookie"

code="$(request --output /dev/null --write-out '%{http_code}' "${BASE_URL}/login")"
[ "$code" = "200" ] || fail "GET /login returned ${code}, expected 200"
log "GET /login -> 200"

# --- Unauthenticated access is rejected --------------------------------------
response="$(request --output /dev/null \
  --write-out '%{http_code} %{redirect_url}\n' "${BASE_URL}/")"
read -r code location <<<"$response"
case "$code" in 301|302|303|307) ;; *) fail "unauthenticated GET / returned ${code}, expected a redirect to /login" ;; esac
case "$location" in */login|*/login\?*) ;; *) fail "unauthenticated GET / redirected to '${location}', expected /login" ;; esac
log "Unauthenticated GET / -> ${code} to /login"

: > "$COOKIES"
response="$(request --output /dev/null \
  --cookie-jar "$COOKIES" \
  --data-urlencode "username=${ADMIN_USER}" \
  --data-urlencode "password=not-the-${APP_PASSWORD}" \
  --write-out '%{http_code} %{redirect_url}\n' "${BASE_URL}/login")"
read -r code location <<<"$response"
case "$location" in */login\?error=*) ;; *) fail "wrong-password login redirected to '${location}' (status ${code}), expected /login?error=..." ;; esac
if grep -q $'\tsession\t' "$COOKIES"; then
  fail "wrong-password login set a session cookie"
fi
log "Wrong-password login rejected without a session"

# --- Valid credentials succeed -----------------------------------------------
: > "$COOKIES"
response="$(request --output /dev/null \
  --cookie-jar "$COOKIES" \
  --data-urlencode "username=${ADMIN_USER}" \
  --data-urlencode "password=${APP_PASSWORD}" \
  --write-out '%{http_code} %{redirect_url}\n' "${BASE_URL}/login")"
read -r code location <<<"$response"
case "$location" in */login*|"") fail "valid login returned ${code} to '${location}', expected a redirect into the app" ;; esac
grep -q $'\tsession\t' "$COOKIES" || fail "valid login did not set a session cookie"
log "Valid login -> ${code} with a session cookie"

response="$(request --location --output /dev/null \
  --cookie "$COOKIES" \
  --write-out '%{http_code} %{url_effective}\n' "${BASE_URL}/")"
read -r code final_url <<<"$response"
[ "$code" = "200" ] || fail "authenticated GET / returned ${code} (ended at ${final_url}), expected 200"
case "$final_url" in */login*) fail "authenticated GET / was sent back to ${final_url}" ;; esac
log "Authenticated GET / -> 200 at ${final_url#"${BASE_URL}"}"

# --- Password changes survive add-on restarts -------------------------------
# /data is persistent across Home Assistant add-on restarts and updates.
NEW_PASSWORD="ci-new-$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')"
UPDATED_APP_PASSWORD="ci-bootstrap-$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')"
response="$(request --cookie "$COOKIES" --cookie-jar "$COOKIES" \
  --data-urlencode "current_password=$APP_PASSWORD" \
  --data-urlencode "new_password=$NEW_PASSWORD" \
  --output /dev/null --write-out '%{http_code} %{redirect_url}\n' \
  "$BASE_URL/account/password")"
read -r code location <<<"$response"
case "$location" in */workspaces\?notice=password_changed) ;; *) fail "password change returned $code to '$location'" ;; esac
log "In-app password change committed"

docker stop --time 10 "$CONTAINER_ID" >/dev/null
printf '{"APP_PASSWORD":"%s","MULTI_USER":"true","ADMIN_USER":"%s","DEFAULT_LANG":"en"}\n' \
  "$UPDATED_APP_PASSWORD" "$ADMIN_USER" > "$WORK_DIR/options.json"
docker start "$CONTAINER_ID" >/dev/null

deadline=$((SECONDS + READY_TIMEOUT))
while :; do
  state="$(docker inspect --format '{{.State.Status}} {{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' "$CONTAINER_ID")"
  case "$state" in
    "running healthy") break ;;
    running\ *) ;;
    *) fail "container did not restart cleanly (state: $state)" ;;
  esac
  if [ "$SECONDS" -ge "$deadline" ]; then
    fail "container did not become healthy after restart within $READY_TIMEOUT seconds"
  fi
  sleep 2
done
log "Container restarted with the same persistent /data volume"

: > "$COOKIES"
response="$(request --output /dev/null --cookie-jar "$COOKIES" \
  --data-urlencode "username=$ADMIN_USER" \
  --data-urlencode "password=$APP_PASSWORD" \
  --write-out '%{http_code} %{redirect_url}\n' "$BASE_URL/login")"
read -r code location <<<"$response"
case "$location" in */login\?error=*) ;; *) fail "old password was accepted after restart" ;; esac
if grep -q 'session' "$COOKIES"; then
  fail "old password set a session cookie after restart"
fi
log "Old password rejected after restart"

: > "$COOKIES"
response="$(request --output /dev/null --cookie-jar "$COOKIES" \
  --data-urlencode "username=$ADMIN_USER" \
  --data-urlencode "password=$NEW_PASSWORD" \
  --write-out '%{http_code} %{redirect_url}\n' "$BASE_URL/login")"
read -r code location <<<"$response"
case "$location" in */login*|"") fail "new password was rejected after restart" ;; esac
grep -q 'session' "$COOKIES" || fail "new password login did not set a session cookie"
log "New password accepted; changed APP_PASSWORD did not override it"

# --- Clean shutdown ----------------------------------------------------------
# The container must still be up after the checks: a crash during them would
# otherwise look like a normal stop below.
running="$(docker inspect --format '{{.State.Running}}' "$CONTAINER_ID")"
[ "$running" = "true" ] || fail "container is no longer running before shutdown (exit code $(docker inspect --format '{{.State.ExitCode}}' "$CONTAINER_ID"))"

docker stop --time 10 "$CONTAINER_ID" >/dev/null
exit_code="$(docker inspect --format '{{.State.ExitCode}}' "$CONTAINER_ID")"
oom="$(docker inspect --format '{{.State.OOMKilled}}' "$CONTAINER_ID")"
[ "$oom" = "false" ] || fail "container was OOM-killed"
# Accepted exit codes on SIGTERM: 0 (graceful), 143 (128+SIGTERM) and 2. The
# app runs as PID 1 via exec in run.sh and installs no SIGTERM handler, so the
# Go runtime's default handling ends the process with exit code 2. Anything
# else, including 137 (SIGKILL after the stop timeout), is a failure.
case "$exit_code" in
  0|2|143) ;;
  *) fail "container did not stop cleanly on SIGTERM (exit code ${exit_code})" ;;
esac
if docker logs "$CONTAINER_ID" 2>&1 | grep -Eq '^panic:|^goroutine [0-9]+ '; then
  fail "container logs contain a Go panic or goroutine trace"
fi
log "Container stopped on SIGTERM (exit code ${exit_code})"

log "All smoke checks passed for ${IMAGE}"
 "$config" ||
    fail "${config} does not point the Home Assistant watchdog at /health"
  if grep -Eq '^watchdog: .*\/login" '[smoke] %s\n' "$*"; }
fail() { printf '[smoke] FAIL: %s\n' "$*" >&2; exit 1; }

# Run curl against the app; report a FAIL (rather than exiting with curl's bare
# status) when the request itself fails, e.g. the connection is refused.
request() {
  local out
  out="$(curl --silent --show-error --max-time 15 "$@" 2>&1)" ||
    fail "request to the app failed: ${out:-curl exited without output}"
  printf '%s\n' "$out"
}

cleanup() {
  local status=$?
  if [ -n "$CONTAINER_ID" ]; then
    if [ "$status" -ne 0 ]; then
      log "Container logs for ${NAME} (${CONTAINER_ID:0:12}):"
      docker logs "$CONTAINER_ID" 2>&1 || true
    fi
    docker rm --force "$CONTAINER_ID" >/dev/null 2>&1 || true
  fi
  rm -rf "$WORK_DIR"
  exit "$status"
}
trap cleanup EXIT

# Same shape as the options the Supervisor writes from the add-on's config.yaml.
printf '{"APP_PASSWORD":"%s","MULTI_USER":"true","ADMIN_USER":"%s","DEFAULT_LANG":"en"}\n' \
  "$APP_PASSWORD" "$ADMIN_USER" > "${WORK_DIR}/options.json"
chmod 644 "${WORK_DIR}/options.json"

log "Starting ${IMAGE} as ${NAME} on ${BASE_URL}"
# The image's own HEALTHCHECK command is kept; only its interval is shortened
# so readiness is detected quickly.
CONTAINER_ID="$(docker run --detach \
  --name "$NAME" \
  --publish "127.0.0.1:${PORT}:8080" \
  --volume "${DATA_DIR}:/data" \
  --volume "${WORK_DIR}/options.json:/data/options.json:ro" \
  --health-interval 2s \
  --health-start-period 5s \
  "$IMAGE")" || fail "docker run failed (is the name ${NAME} or port ${PORT} already in use?)"

# --- Readiness ---------------------------------------------------------------
deadline=$((SECONDS + READY_TIMEOUT))
while :; do
  state="$(docker inspect --format '{{.State.Status}} {{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' "$CONTAINER_ID")"
  case "$state" in
    "running healthy") break ;;
    running\ *) ;;
    *) fail "container is not running (state: ${state})" ;;
  esac
  if [ "$SECONDS" -ge "$deadline" ]; then
    fail "container did not become healthy within ${READY_TIMEOUT}s (state: ${state})"
  fi
  sleep 2
done
log "Container is running and healthy"

code="$(request --output /dev/null --write-out '%{http_code}' "${BASE_URL}/login")"
[ "$code" = "200" ] || fail "GET /login returned ${code}, expected 200"
log "GET /login -> 200"

# --- Unauthenticated access is rejected --------------------------------------
response="$(request --output /dev/null \
  --write-out '%{http_code} %{redirect_url}\n' "${BASE_URL}/")"
read -r code location <<<"$response"
case "$code" in 301|302|303|307) ;; *) fail "unauthenticated GET / returned ${code}, expected a redirect to /login" ;; esac
case "$location" in */login|*/login\?*) ;; *) fail "unauthenticated GET / redirected to '${location}', expected /login" ;; esac
log "Unauthenticated GET / -> ${code} to /login"

: > "$COOKIES"
response="$(request --output /dev/null \
  --cookie-jar "$COOKIES" \
  --data-urlencode "username=${ADMIN_USER}" \
  --data-urlencode "password=not-the-${APP_PASSWORD}" \
  --write-out '%{http_code} %{redirect_url}\n' "${BASE_URL}/login")"
read -r code location <<<"$response"
case "$location" in */login\?error=*) ;; *) fail "wrong-password login redirected to '${location}' (status ${code}), expected /login?error=..." ;; esac
if grep -q $'\tsession\t' "$COOKIES"; then
  fail "wrong-password login set a session cookie"
fi
log "Wrong-password login rejected without a session"

# --- Valid credentials succeed -----------------------------------------------
: > "$COOKIES"
response="$(request --output /dev/null \
  --cookie-jar "$COOKIES" \
  --data-urlencode "username=${ADMIN_USER}" \
  --data-urlencode "password=${APP_PASSWORD}" \
  --write-out '%{http_code} %{redirect_url}\n' "${BASE_URL}/login")"
read -r code location <<<"$response"
case "$location" in */login*|"") fail "valid login returned ${code} to '${location}', expected a redirect into the app" ;; esac
grep -q $'\tsession\t' "$COOKIES" || fail "valid login did not set a session cookie"
log "Valid login -> ${code} with a session cookie"

response="$(request --location --output /dev/null \
  --cookie "$COOKIES" \
  --write-out '%{http_code} %{url_effective}\n' "${BASE_URL}/")"
read -r code final_url <<<"$response"
[ "$code" = "200" ] || fail "authenticated GET / returned ${code} (ended at ${final_url}), expected 200"
case "$final_url" in */login*) fail "authenticated GET / was sent back to ${final_url}" ;; esac
log "Authenticated GET / -> 200 at ${final_url#"${BASE_URL}"}"

# --- Password changes survive add-on restarts -------------------------------
# /data is persistent across Home Assistant add-on restarts and updates.
NEW_PASSWORD="ci-new-$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')"
UPDATED_APP_PASSWORD="ci-bootstrap-$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')"
response="$(request --cookie "$COOKIES" --cookie-jar "$COOKIES" \
  --data-urlencode "current_password=$APP_PASSWORD" \
  --data-urlencode "new_password=$NEW_PASSWORD" \
  --output /dev/null --write-out '%{http_code} %{redirect_url}\n' \
  "$BASE_URL/account/password")"
read -r code location <<<"$response"
case "$location" in */workspaces\?notice=password_changed) ;; *) fail "password change returned $code to '$location'" ;; esac
log "In-app password change committed"

docker stop --time 10 "$CONTAINER_ID" >/dev/null
printf '{"APP_PASSWORD":"%s","MULTI_USER":"true","ADMIN_USER":"%s","DEFAULT_LANG":"en"}\n' \
  "$UPDATED_APP_PASSWORD" "$ADMIN_USER" > "$WORK_DIR/options.json"
docker start "$CONTAINER_ID" >/dev/null

deadline=$((SECONDS + READY_TIMEOUT))
while :; do
  state="$(docker inspect --format '{{.State.Status}} {{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' "$CONTAINER_ID")"
  case "$state" in
    "running healthy") break ;;
    running\ *) ;;
    *) fail "container did not restart cleanly (state: $state)" ;;
  esac
  if [ "$SECONDS" -ge "$deadline" ]; then
    fail "container did not become healthy after restart within $READY_TIMEOUT seconds"
  fi
  sleep 2
done
log "Container restarted with the same persistent /data volume"

: > "$COOKIES"
response="$(request --output /dev/null --cookie-jar "$COOKIES" \
  --data-urlencode "username=$ADMIN_USER" \
  --data-urlencode "password=$APP_PASSWORD" \
  --write-out '%{http_code} %{redirect_url}\n' "$BASE_URL/login")"
read -r code location <<<"$response"
case "$location" in */login\?error=*) ;; *) fail "old password was accepted after restart" ;; esac
if grep -q 'session' "$COOKIES"; then
  fail "old password set a session cookie after restart"
fi
log "Old password rejected after restart"

: > "$COOKIES"
response="$(request --output /dev/null --cookie-jar "$COOKIES" \
  --data-urlencode "username=$ADMIN_USER" \
  --data-urlencode "password=$NEW_PASSWORD" \
  --write-out '%{http_code} %{redirect_url}\n' "$BASE_URL/login")"
read -r code location <<<"$response"
case "$location" in */login*|"") fail "new password was rejected after restart" ;; esac
grep -q 'session' "$COOKIES" || fail "new password login did not set a session cookie"
log "New password accepted; changed APP_PASSWORD did not override it"

# --- Clean shutdown ----------------------------------------------------------
# The container must still be up after the checks: a crash during them would
# otherwise look like a normal stop below.
running="$(docker inspect --format '{{.State.Running}}' "$CONTAINER_ID")"
[ "$running" = "true" ] || fail "container is no longer running before shutdown (exit code $(docker inspect --format '{{.State.ExitCode}}' "$CONTAINER_ID"))"

docker stop --time 10 "$CONTAINER_ID" >/dev/null
exit_code="$(docker inspect --format '{{.State.ExitCode}}' "$CONTAINER_ID")"
oom="$(docker inspect --format '{{.State.OOMKilled}}' "$CONTAINER_ID")"
[ "$oom" = "false" ] || fail "container was OOM-killed"
# Accepted exit codes on SIGTERM: 0 (graceful), 143 (128+SIGTERM) and 2. The
# app runs as PID 1 via exec in run.sh and installs no SIGTERM handler, so the
# Go runtime's default handling ends the process with exit code 2. Anything
# else, including 137 (SIGKILL after the stop timeout), is a failure.
case "$exit_code" in
  0|2|143) ;;
  *) fail "container did not stop cleanly on SIGTERM (exit code ${exit_code})" ;;
esac
if docker logs "$CONTAINER_ID" 2>&1 | grep -Eq '^panic:|^goroutine [0-9]+ '; then
  fail "container logs contain a Go panic or goroutine trace"
fi
log "Container stopped on SIGTERM (exit code ${exit_code})"

log "All smoke checks passed for ${IMAGE}"
 "$config"; then
    fail "${config} still points the Home Assistant watchdog at /login"
  fi
done

log() { printf '[smoke] %s\n' "$*"; }
fail() { printf '[smoke] FAIL: %s\n' "$*" >&2; exit 1; }

# Run curl against the app; report a FAIL (rather than exiting with curl's bare
# status) when the request itself fails, e.g. the connection is refused.
request() {
  local out
  out="$(curl --silent --show-error --max-time 15 "$@" 2>&1)" ||
    fail "request to the app failed: ${out:-curl exited without output}"
  printf '%s\n' "$out"
}

cleanup() {
  local status=$?
  if [ -n "$CONTAINER_ID" ]; then
    if [ "$status" -ne 0 ]; then
      log "Container logs for ${NAME} (${CONTAINER_ID:0:12}):"
      docker logs "$CONTAINER_ID" 2>&1 || true
    fi
    docker rm --force "$CONTAINER_ID" >/dev/null 2>&1 || true
  fi
  rm -rf "$WORK_DIR"
  exit "$status"
}
trap cleanup EXIT

# Same shape as the options the Supervisor writes from the add-on's config.yaml.
printf '{"APP_PASSWORD":"%s","MULTI_USER":"true","ADMIN_USER":"%s","DEFAULT_LANG":"en"}\n' \
  "$APP_PASSWORD" "$ADMIN_USER" > "${WORK_DIR}/options.json"
chmod 644 "${WORK_DIR}/options.json"

log "Starting ${IMAGE} as ${NAME} on ${BASE_URL}"
# The image's own HEALTHCHECK command is kept; only its interval is shortened
# so readiness is detected quickly.
CONTAINER_ID="$(docker run --detach \
  --name "$NAME" \
  --publish "127.0.0.1:${PORT}:8080" \
  --volume "${DATA_DIR}:/data" \
  --volume "${WORK_DIR}/options.json:/data/options.json:ro" \
  --health-interval 2s \
  --health-start-period 5s \
  "$IMAGE")" || fail "docker run failed (is the name ${NAME} or port ${PORT} already in use?)"

# --- Readiness ---------------------------------------------------------------
deadline=$((SECONDS + READY_TIMEOUT))
while :; do
  state="$(docker inspect --format '{{.State.Status}} {{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' "$CONTAINER_ID")"
  case "$state" in
    "running healthy") break ;;
    running\ *) ;;
    *) fail "container is not running (state: ${state})" ;;
  esac
  if [ "$SECONDS" -ge "$deadline" ]; then
    fail "container did not become healthy within ${READY_TIMEOUT}s (state: ${state})"
  fi
  sleep 2
done
log "Container is running and healthy"

code="$(request --output /dev/null --write-out '%{http_code}' "${BASE_URL}/login")"
[ "$code" = "200" ] || fail "GET /login returned ${code}, expected 200"
log "GET /login -> 200"

# --- Unauthenticated access is rejected --------------------------------------
response="$(request --output /dev/null \
  --write-out '%{http_code} %{redirect_url}\n' "${BASE_URL}/")"
read -r code location <<<"$response"
case "$code" in 301|302|303|307) ;; *) fail "unauthenticated GET / returned ${code}, expected a redirect to /login" ;; esac
case "$location" in */login|*/login\?*) ;; *) fail "unauthenticated GET / redirected to '${location}', expected /login" ;; esac
log "Unauthenticated GET / -> ${code} to /login"

: > "$COOKIES"
response="$(request --output /dev/null \
  --cookie-jar "$COOKIES" \
  --data-urlencode "username=${ADMIN_USER}" \
  --data-urlencode "password=not-the-${APP_PASSWORD}" \
  --write-out '%{http_code} %{redirect_url}\n' "${BASE_URL}/login")"
read -r code location <<<"$response"
case "$location" in */login\?error=*) ;; *) fail "wrong-password login redirected to '${location}' (status ${code}), expected /login?error=..." ;; esac
if grep -q $'\tsession\t' "$COOKIES"; then
  fail "wrong-password login set a session cookie"
fi
log "Wrong-password login rejected without a session"

# --- Valid credentials succeed -----------------------------------------------
: > "$COOKIES"
response="$(request --output /dev/null \
  --cookie-jar "$COOKIES" \
  --data-urlencode "username=${ADMIN_USER}" \
  --data-urlencode "password=${APP_PASSWORD}" \
  --write-out '%{http_code} %{redirect_url}\n' "${BASE_URL}/login")"
read -r code location <<<"$response"
case "$location" in */login*|"") fail "valid login returned ${code} to '${location}', expected a redirect into the app" ;; esac
grep -q $'\tsession\t' "$COOKIES" || fail "valid login did not set a session cookie"
log "Valid login -> ${code} with a session cookie"

response="$(request --location --output /dev/null \
  --cookie "$COOKIES" \
  --write-out '%{http_code} %{url_effective}\n' "${BASE_URL}/")"
read -r code final_url <<<"$response"
[ "$code" = "200" ] || fail "authenticated GET / returned ${code} (ended at ${final_url}), expected 200"
case "$final_url" in */login*) fail "authenticated GET / was sent back to ${final_url}" ;; esac
log "Authenticated GET / -> 200 at ${final_url#"${BASE_URL}"}"

# --- Password changes survive add-on restarts -------------------------------
# /data is persistent across Home Assistant add-on restarts and updates.
NEW_PASSWORD="ci-new-$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')"
UPDATED_APP_PASSWORD="ci-bootstrap-$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')"
response="$(request --cookie "$COOKIES" --cookie-jar "$COOKIES" \
  --data-urlencode "current_password=$APP_PASSWORD" \
  --data-urlencode "new_password=$NEW_PASSWORD" \
  --output /dev/null --write-out '%{http_code} %{redirect_url}\n' \
  "$BASE_URL/account/password")"
read -r code location <<<"$response"
case "$location" in */workspaces\?notice=password_changed) ;; *) fail "password change returned $code to '$location'" ;; esac
log "In-app password change committed"

docker stop --time 10 "$CONTAINER_ID" >/dev/null
printf '{"APP_PASSWORD":"%s","MULTI_USER":"true","ADMIN_USER":"%s","DEFAULT_LANG":"en"}\n' \
  "$UPDATED_APP_PASSWORD" "$ADMIN_USER" > "$WORK_DIR/options.json"
docker start "$CONTAINER_ID" >/dev/null

deadline=$((SECONDS + READY_TIMEOUT))
while :; do
  state="$(docker inspect --format '{{.State.Status}} {{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' "$CONTAINER_ID")"
  case "$state" in
    "running healthy") break ;;
    running\ *) ;;
    *) fail "container did not restart cleanly (state: $state)" ;;
  esac
  if [ "$SECONDS" -ge "$deadline" ]; then
    fail "container did not become healthy after restart within $READY_TIMEOUT seconds"
  fi
  sleep 2
done
log "Container restarted with the same persistent /data volume"

: > "$COOKIES"
response="$(request --output /dev/null --cookie-jar "$COOKIES" \
  --data-urlencode "username=$ADMIN_USER" \
  --data-urlencode "password=$APP_PASSWORD" \
  --write-out '%{http_code} %{redirect_url}\n' "$BASE_URL/login")"
read -r code location <<<"$response"
case "$location" in */login\?error=*) ;; *) fail "old password was accepted after restart" ;; esac
if grep -q 'session' "$COOKIES"; then
  fail "old password set a session cookie after restart"
fi
log "Old password rejected after restart"

: > "$COOKIES"
response="$(request --output /dev/null --cookie-jar "$COOKIES" \
  --data-urlencode "username=$ADMIN_USER" \
  --data-urlencode "password=$NEW_PASSWORD" \
  --write-out '%{http_code} %{redirect_url}\n' "$BASE_URL/login")"
read -r code location <<<"$response"
case "$location" in */login*|"") fail "new password was rejected after restart" ;; esac
grep -q 'session' "$COOKIES" || fail "new password login did not set a session cookie"
log "New password accepted; changed APP_PASSWORD did not override it"

# --- Clean shutdown ----------------------------------------------------------
# The container must still be up after the checks: a crash during them would
# otherwise look like a normal stop below.
running="$(docker inspect --format '{{.State.Running}}' "$CONTAINER_ID")"
[ "$running" = "true" ] || fail "container is no longer running before shutdown (exit code $(docker inspect --format '{{.State.ExitCode}}' "$CONTAINER_ID"))"

docker stop --time 10 "$CONTAINER_ID" >/dev/null
exit_code="$(docker inspect --format '{{.State.ExitCode}}' "$CONTAINER_ID")"
oom="$(docker inspect --format '{{.State.OOMKilled}}' "$CONTAINER_ID")"
[ "$oom" = "false" ] || fail "container was OOM-killed"
# Accepted exit codes on SIGTERM: 0 (graceful), 143 (128+SIGTERM) and 2. The
# app runs as PID 1 via exec in run.sh and installs no SIGTERM handler, so the
# Go runtime's default handling ends the process with exit code 2. Anything
# else, including 137 (SIGKILL after the stop timeout), is a failure.
case "$exit_code" in
  0|2|143) ;;
  *) fail "container did not stop cleanly on SIGTERM (exit code ${exit_code})" ;;
esac
if docker logs "$CONTAINER_ID" 2>&1 | grep -Eq '^panic:|^goroutine [0-9]+ '; then
  fail "container logs contain a Go panic or goroutine trace"
fi
log "Container stopped on SIGTERM (exit code ${exit_code})"

log "All smoke checks passed for ${IMAGE}"
