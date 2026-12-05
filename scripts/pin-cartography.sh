#!/usr/bin/env bash
# Pin the production add-on (cartography/) to an exact Cartography commit and
# bump its add-on version by one patch release, matching the manual updates
# made so far (e.g. 1.1.7 -> 1.1.8 together with a new CARTOGRAPHY_REF).
#
# Usage: scripts/pin-cartography.sh <40-character Cartography commit SHA> [repo-root]
#
# Only the production add-on is changed. The test add-on (cartography-test/)
# keeps its own pin and version.
#
# Prints key=value lines (old_ref, new_ref, old_version, new_version, changed)
# so that a workflow can append them to $GITHUB_OUTPUT.
set -euo pipefail

sha=$(printf '%s' "${1:-}" | tr '[:upper:]' '[:lower:]')
root="${2:-$(cd "$(dirname "$0")/.." && pwd)}"
dockerfile="$root/cartography/Dockerfile"
config="$root/cartography/config.yaml"

if [[ ! "$sha" =~ ^[0-9a-f]{40}$ ]]; then
  echo "error: expected a full 40-character lowercase hex commit SHA, got '${sha}'" >&2
  exit 2
fi

ref_pattern='^ARG CARTOGRAPHY_REF=([0-9a-f]{40})$'
ref_lines=$(grep -cE "$ref_pattern" "$dockerfile" || true)
if [[ "$ref_lines" != "1" ]]; then
  echo "error: expected exactly one 'ARG CARTOGRAPHY_REF=<sha>' line in $dockerfile, found $ref_lines" >&2
  exit 1
fi
old_ref=$(grep -E "$ref_pattern" "$dockerfile" | sed -E "s/$ref_pattern/\\1/")

version_pattern='^version: "([0-9]+)\.([0-9]+)\.([0-9]+)"$'
version_lines=$(grep -cE "$version_pattern" "$config" || true)
if [[ "$version_lines" != "1" ]]; then
  echo "error: expected exactly one 'version: \"X.Y.Z\"' line in $config, found $version_lines" >&2
  exit 1
fi
old_version=$(grep -E "$version_pattern" "$config" | sed -E 's/^version: "(.*)"$/\1/')

if [[ "$old_ref" == "$sha" ]]; then
  printf 'old_ref=%s\nnew_ref=%s\nold_version=%s\nnew_version=%s\nchanged=false\n' \
    "$old_ref" "$sha" "$old_version" "$old_version"
  exit 0
fi

IFS=. read -r major minor patch <<<"$old_version"
new_version="${major}.${minor}.$((10#$patch + 1))"

# Build both new files first and replace the originals only when both succeeded,
# so a failure cannot leave the pin and the version out of step.
tmp_dockerfile=$(mktemp)
tmp_config=$(mktemp)
trap 'rm -f "$tmp_dockerfile" "$tmp_config"' EXIT
sed -E "s/^ARG CARTOGRAPHY_REF=[0-9a-f]{40}$/ARG CARTOGRAPHY_REF=${sha}/" "$dockerfile" >"$tmp_dockerfile"
sed -E "s/^version: \"[0-9]+\.[0-9]+\.[0-9]+\"$/version: \"${new_version}\"/" "$config" >"$tmp_config"
grep -qx "ARG CARTOGRAPHY_REF=${sha}" "$tmp_dockerfile"
grep -qx "version: \"${new_version}\"" "$tmp_config"
cat "$tmp_dockerfile" >"$dockerfile"
cat "$tmp_config" >"$config"

printf 'old_ref=%s\nnew_ref=%s\nold_version=%s\nnew_version=%s\nchanged=true\n' \
  "$old_ref" "$sha" "$old_version" "$new_version"
