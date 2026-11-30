#!/bin/sh
set -eu

OPTIONS_FILE="/data/options.json"

if [ ! -f "$OPTIONS_FILE" ]; then
  echo "Home Assistant app options file not found: $OPTIONS_FILE" >&2
  exit 1
fi

APP_PASSWORD="$(jq -r '.APP_PASSWORD // empty' "$OPTIONS_FILE")"
MULTI_USER="$(jq -r '.MULTI_USER // "true"' "$OPTIONS_FILE")"
ADMIN_USER="$(jq -r '.ADMIN_USER // "admin"' "$OPTIONS_FILE")"
DEFAULT_LANG="$(jq -r '.DEFAULT_LANG // "en"' "$OPTIONS_FILE")"

if [ "${#APP_PASSWORD}" -lt 8 ]; then
  echo "Set APP_PASSWORD to at least 8 characters in the app Configuration tab." >&2
  exit 1
fi

export APP_PASSWORD MULTI_USER ADMIN_USER DEFAULT_LANG

exec /app/shopping-list
