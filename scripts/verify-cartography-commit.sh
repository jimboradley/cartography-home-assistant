#!/usr/bin/env bash
# Verify, through the GitHub API, that a Cartography commit is ready to be
# packaged: it must be reachable from the default branch and every required
# check must have completed successfully on that exact commit.
#
# Usage: scripts/verify-cartography-commit.sh <40-character commit SHA>
# Requires: gh (authenticated, or a public repository), jq.
# Environment:
#   CARTOGRAPHY_REPO     owner/name of the application repository
#                        (default: jimboradley/Cartography)
#   CARTOGRAPHY_BRANCH   branch the commit must be on (default: main)
#   REQUIRED_CHECKS      newline-separated check names that must have succeeded
#                        (default: the Cartography main branch's required checks)
#
# Exit codes: 0 ready, 2 bad input, 3 not on the branch,
#             4 checks pending (queued, in progress, or not created yet: CI jobs
#               that depend on other jobs only appear once those finish),
#             5 a required check completed without success.
set -euo pipefail

sha=$(printf '%s' "${1:-}" | tr '[:upper:]' '[:lower:]')
repo="${CARTOGRAPHY_REPO:-jimboradley/Cartography}"
branch="${CARTOGRAPHY_BRANCH:-main}"
default_checks=$'Go, JavaScript, and CSS checks\nDocker and browser smoke tests\nHome Assistant test add-on build and smoke test'
required_checks="${REQUIRED_CHECKS:-$default_checks}"

if [[ ! "$sha" =~ ^[0-9a-f]{40}$ ]]; then
  echo "error: expected a full 40-character lowercase hex commit SHA, got '${sha}'" >&2
  exit 2
fi

# compare/<sha>...<branch>: behind_by == 0 means every commit of <sha> is in <branch>.
behind_by=$(gh api "repos/${repo}/compare/${sha}...${branch}" --jq '.behind_by')
if [[ "$behind_by" != "0" ]]; then
  echo "error: ${repo}@${sha} is not on ${branch}" >&2
  exit 3
fi

runs=$(gh api --paginate "repos/${repo}/commits/${sha}/check-runs?filter=latest&per_page=100" \
  --jq '.check_runs[] | select(.app.slug == "github-actions") | {name, status, conclusion}' | jq -s '.')

pending=0
failed=0
while IFS= read -r check; do
  [[ -z "$check" ]] && continue
  result=$(jq -r --arg name "$check" \
    '[.[] | select(.name == $name)] | if length == 0 then "pending"
     elif .[0].status != "completed" then "pending"
     else .[0].conclusion end' <<<"$runs")
  echo "${check}: ${result}"
  case "$result" in
    success) ;;
    pending) pending=1 ;;
    *) failed=1 ;;
  esac
done <<<"$required_checks"

if [[ "$failed" == 1 ]]; then
  echo "error: required checks did not all succeed for ${repo}@${sha}" >&2
  exit 5
fi
if [[ "$pending" == 1 ]]; then
  echo "error: required checks are still running for ${repo}@${sha}" >&2
  exit 4
fi
echo "${repo}@${sha} is on ${branch} and all required checks succeeded."
