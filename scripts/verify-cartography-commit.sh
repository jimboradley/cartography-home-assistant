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
#   CI_WORKFLOW          workflow file that creates those checks (default: ci.yml)
#   RECENT_MINUTES       how long a commit with no CI run yet counts as pending
#                        (default: 60)
#
# Exit codes: 0 ready, 2 bad input, 3 not on the branch,
#             4 checks pending: queued or in progress, or not created yet while
#               the CI workflow's push run is still queued or in progress (jobs
#               that depend on other jobs only appear once those finish), or no
#               run exists yet for a commit younger than RECENT_MINUTES,
#             5 a required check completed without success, or required checks
#               are missing although the CI run finished (for example it was
#               cancelled before its jobs started) or never started.
set -euo pipefail

sha=$(printf '%s' "${1:-}" | tr '[:upper:]' '[:lower:]')
repo="${CARTOGRAPHY_REPO:-jimboradley/Cartography}"
branch="${CARTOGRAPHY_BRANCH:-main}"
default_checks=$'Go, JavaScript, and CSS checks\nDocker and browser smoke tests\nHome Assistant test add-on build and smoke test'
required_checks="${REQUIRED_CHECKS:-$default_checks}"
ci_workflow="${CI_WORKFLOW:-ci.yml}"
recent_minutes="${RECENT_MINUTES:-60}"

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
missing=0
failed=0
while IFS= read -r check; do
  [[ -z "$check" ]] && continue
  result=$(jq -r --arg name "$check" \
    '[.[] | select(.name == $name)] | if length == 0 then "missing"
     elif .[0].status != "completed" then "pending"
     else .[0].conclusion end' <<<"$runs")
  echo "${check}: ${result}"
  case "$result" in
    success) ;;
    pending) pending=1 ;;
    missing) missing=1 ;;
    *) failed=1 ;;
  esac
done <<<"$required_checks"

if [[ "$failed" == 1 ]]; then
  echo "error: required checks did not all succeed for ${repo}@${sha}" >&2
  exit 5
fi
if [[ "$missing" == 1 ]]; then
  # A missing check is pending only while the CI run that would create it can still do so.
  ci_status=$(gh api "repos/${repo}/actions/workflows/${ci_workflow}/runs?head_sha=${sha}&event=push&per_page=1" \
    --jq '.workflow_runs[0] | select(. != null) | "\(.status) \(.conclusion // "none") \(.html_url)"')
  if [[ -n "$ci_status" ]]; then
    echo "${ci_workflow} push run: ${ci_status}"
    if [[ "$ci_status" == completed* ]]; then
      echo "error: the ${ci_workflow} run for ${repo}@${sha} finished without creating every required check" >&2
      exit 5
    fi
    pending=1
  else
    committed=$(gh api "repos/${repo}/commits/${sha}" --jq '.commit.committer.date')
    age_minutes=$(( ($(date -u +%s) - $(date -u -d "$committed" +%s)) / 60 ))
    if (( age_minutes >= recent_minutes )); then
      echo "error: no ${ci_workflow} push run exists for ${repo}@${sha}, committed ${age_minutes} minutes ago" >&2
      exit 5
    fi
    echo "${ci_workflow} push run: not started yet (commit is ${age_minutes} minutes old)"
    pending=1
  fi
fi
if [[ "$pending" == 1 ]]; then
  echo "error: required checks are still running for ${repo}@${sha}" >&2
  exit 4
fi
echo "${repo}@${sha} is on ${branch} and all required checks succeeded."
