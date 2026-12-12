#!/bin/sh
set -eu

OPTIONS_FILE="/data/options.json"

if [ ! -f "$OPTIONS_FILE" ]; then
  echo "Home Assistant app options file not found: $OPTIONS_FILE" >&2
  exit 1
fi

# APP_PASSWORD is no longer a user-configurable add-on option. Read it only
# when an older installation still has it in Supervisor's persisted options;
# upstream Cartography consumes it once to migrate a legacy single-user
# credential into the database. A stored database credential always wins.
LEGACY_APP_PASSWORD="$(jq -r '.APP_PASSWORD // empty' "$OPTIONS_FILE")"
MULTI_USER="$(jq -r '.MULTI_USER // "false"' "$OPTIONS_FILE")"
ADMIN_USER="$(jq -r '.ADMIN_USER // "admin"' "$OPTIONS_FILE")"
DEFAULT_LANG="$(jq -r '.DEFAULT_LANG // "en"' "$OPTIONS_FILE")"

unset APP_PASSWORD || true
if [ -n "$LEGACY_APP_PASSWORD" ]; then
  APP_PASSWORD="$LEGACY_APP_PASSWORD"
  export APP_PASSWORD
fi

export MULTI_USER ADMIN_USER DEFAULT_LANG

exec /app/shopping-list
