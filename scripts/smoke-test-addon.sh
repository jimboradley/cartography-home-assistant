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
COOKIES="${WORK_DIR}/cookies.txt"

log() { printf '[smoke] %s\n' "$*"; }
fail() { printf '[smoke] FAIL: %s\n' "$*" >&2; exit 1; }

cleanup() {
  local status=$?
  if [ "$status" -ne 0 ]; then
    log "Container logs for ${NAME}:"
    docker logs "$NAME" 2>&1 || true
  fi
  docker rm --force "$NAME" >/dev/null 2>&1 || true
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
docker run --detach \
  --name "$NAME" \
  --publish "127.0.0.1:${PORT}:8080" \
  --volume "${WORK_DIR}/options.json:/data/options.json:ro" \
  --health-interval 2s \
  --health-start-period 5s \
  "$IMAGE" >/dev/null

# --- Readiness ---------------------------------------------------------------
deadline=$((SECONDS + READY_TIMEOUT))
while :; do
  state="$(docker inspect --format '{{.State.Status}} {{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' "$NAME")"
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

code="$(curl --silent --output /dev/null --write-out '%{http_code}' "${BASE_URL}/login")"
[ "$code" = "200" ] || fail "GET /login returned ${code}, expected 200"
log "GET /login -> 200"

# --- Unauthenticated access is rejected --------------------------------------
read -r code location < <(curl --silent --output /dev/null \
  --write-out '%{http_code} %{redirect_url}\n' "${BASE_URL}/")
case "$code" in 301|302|303|307) ;; *) fail "unauthenticated GET / returned ${code}, expected a redirect to /login" ;; esac
case "$location" in */login) ;; *) fail "unauthenticated GET / redirected to '${location}', expected /login" ;; esac
log "Unauthenticated GET / -> ${code} to /login"

: > "$COOKIES"
read -r code location < <(curl --silent --output /dev/null \
  --cookie-jar "$COOKIES" \
  --data-urlencode "username=${ADMIN_USER}" \
  --data-urlencode "password=not-the-${APP_PASSWORD}" \
  --write-out '%{http_code} %{redirect_url}\n' "${BASE_URL}/login")
case "$location" in */login\?error=*) ;; *) fail "wrong-password login redirected to '${location}' (status ${code}), expected /login?error=..." ;; esac
if grep -q $'\tsession\t' "$COOKIES"; then
  fail "wrong-password login set a session cookie"
fi
log "Wrong-password login rejected without a session"

# --- Valid credentials succeed -----------------------------------------------
: > "$COOKIES"
read -r code location < <(curl --silent --output /dev/null \
  --cookie-jar "$COOKIES" \
  --data-urlencode "username=${ADMIN_USER}" \
  --data-urlencode "password=${APP_PASSWORD}" \
  --write-out '%{http_code} %{redirect_url}\n' "${BASE_URL}/login")
case "$location" in */login*|"") fail "valid login returned ${code} to '${location}', expected a redirect into the app" ;; esac
grep -q $'\tsession\t' "$COOKIES" || fail "valid login did not set a session cookie"
log "Valid login -> ${code} with a session cookie"

read -r code final_url < <(curl --silent --location --output /dev/null \
  --cookie "$COOKIES" \
  --write-out '%{http_code} %{url_effective}\n' "${BASE_URL}/")
[ "$code" = "200" ] || fail "authenticated GET / returned ${code} (ended at ${final_url}), expected 200"
case "$final_url" in */login*) fail "authenticated GET / was sent back to ${final_url}" ;; esac
log "Authenticated GET / -> 200 at ${final_url#"${BASE_URL}"}"

# --- Clean shutdown ----------------------------------------------------------
# A container that ignores SIGTERM is killed after the timeout (exit 137).
docker stop --time 10 "$NAME" >/dev/null
exit_code="$(docker inspect --format '{{.State.ExitCode}}' "$NAME")"
oom="$(docker inspect --format '{{.State.OOMKilled}}' "$NAME")"
if [ "$exit_code" = "137" ] || [ "$oom" = "true" ]; then
  fail "container did not stop on SIGTERM (exit code ${exit_code}, OOMKilled ${oom})"
fi
log "Container stopped on SIGTERM (exit code ${exit_code})"

log "All smoke checks passed for ${IMAGE}"
