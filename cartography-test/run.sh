#!/bin/sh
set -eu

OPTIONS_FILE="/data/options.json"

if [ ! -f "$OPTIONS_FILE" ]; then
  echo "Home Assistant app options file not found: $OPTIONS_FILE" >&2
  exit 1
fi

# Keep upgrade compatibility with old test-channel installs. The legacy value
# is passed through only as upstream's one-time migration input; it is no
# longer exposed as a Home Assistant option or used as ongoing auth state.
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
