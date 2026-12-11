#!/usr/bin/env bash
# Decide whether to open an add-on update PR for a Cartography commit, and
# which open update PRs that PR would supersede. Changes nothing.
#
# Usage: scripts/plan-cartography-update.sh <40-character Cartography commit SHA> [repo-root]
# Requires: gh, jq. Environment:
#   HA_REPO            owner/name of this repository (default: $GITHUB_REPOSITORY,
#                      else jimboradley/cartography-home-assistant)
#   CARTOGRAPHY_REPO   owner/name of the application repository (default: jimboradley/Cartography)
#   GH_TOKEN           token for HA_REPO API calls (optional locally if gh is logged in)
#   CARTOGRAPHY_TOKEN  token for CARTOGRAPHY_REPO API calls (default: GH_TOKEN)
#   FORCE              "true" to ignore closed PRs for this commit (an open PR for
#                      it still means nothing to do)
#
# Update PRs use the branch auto/cartography-<full SHA>, so each branch name
# identifies its Cartography commit exactly. Rules:
# - Nothing to do when main already pins the commit, or the commit does not
#   descend from the current pin (never move the pin backwards or sideways).
# - Nothing to do when a PR for this commit already exists, open or closed.
#   A closed one was a person's decision; reopen it, or run with FORCE=true.
# - Nothing to do when an open update PR pins a commit that is not an ancestor
#   of this one (that PR is newer or on another line of history).
# - Otherwise open a PR; open update PRs for ancestor commits are superseded.
#   A leftover branch with no PR (for example from a failed PR creation) is
#   rebuilt from main.
#
# Prints key=value lines: needed, reason, branch, branch_sha (empty when the
# branch does not exist), supersede (space-separated PR numbers).
set -euo pipefail

sha=$(printf '%s' "${1:-}" | tr '[:upper:]' '[:lower:]')
root="${2:-$(cd "$(dirname "$0")/.." && pwd)}"
ha_repo="${HA_REPO:-${GITHUB_REPOSITORY:-jimboradley/cartography-home-assistant}}"
export HA_REPO="$ha_repo"
force="${FORCE:-false}"
cartography_repo="${CARTOGRAPHY_REPO:-jimboradley/Cartography}"
prefix="auto/cartography-"
export UPDATE_PREFIX="$prefix"
branch="${prefix}${sha}"

if [[ ! "$sha" =~ ^[0-9a-f]{40}$ ]]; then
  echo "error: expected a full 40-character hex commit SHA, got '${1:-}'" >&2
  exit 2
fi

cgh() { GH_TOKEN="${CARTOGRAPHY_TOKEN:-${GH_TOKEN:-}}" gh "$@"; }

# Prints 0 when $1 is an ancestor of (or equal to) $2 in the Cartography repository.
behind_by() { cgh api "repos/${cartography_repo}/compare/${1}...${2}" --jq '.behind_by'; }

result() {
  printf 'needed=%s\nreason=%s\nbranch=%s\nbranch_sha=%s\nsupersede=%s\n' \
    "$1" "$2" "$branch" "${branch_sha:-}" "${supersede:-}"
  exit 0
}

branch_sha=""
supersede=""

current=$(sed -nE 's/^ARG CARTOGRAPHY_REF=([0-9a-f]{40})$/\1/p' "$root/cartography/Dockerfile")
if [[ ! "$current" =~ ^[0-9a-f]{40}$ ]]; then
  echo "error: could not read the current CARTOGRAPHY_REF from cartography/Dockerfile" >&2
  exit 1
fi
if [[ "$current" == "$sha" ]]; then
  result false "main already pins ${sha}"
fi
if [[ "$(behind_by "$current" "$sha")" != "0" ]]; then
  result false "${sha} does not descend from the current pin ${current}"
fi

prs=$(gh api --paginate "repos/${ha_repo}/pulls?state=all&base=main&per_page=100" \
  --jq '.[] | select(.head.repo.full_name == env.HA_REPO and (.head.ref | startswith(env.UPDATE_PREFIX)))
              | {number, state, ref: .head.ref, url: .html_url}' | jq -s '.')

open_pr=$(jq -r --arg b "$branch" '[.[] | select(.ref == $b and .state == "open")][0] // empty | .url' <<<"$prs")
if [[ -n "$open_pr" ]]; then
  result false "an open pull request for ${sha} already exists (${open_pr})"
fi
closed_pr=$(jq -r --arg b "$branch" '[.[] | select(.ref == $b and .state != "open")][0] // empty | .url' <<<"$prs")
if [[ -n "$closed_pr" && "$force" != "true" ]]; then
  result false "a pull request for ${sha} was closed (${closed_pr}); reopen it, or run the workflow manually with force to prepare it again"
fi

while IFS=$'\t' read -r number ref; do
  [[ -z "$number" ]] && continue
  other="${ref#"$prefix"}"
  if [[ ! "$other" =~ ^[0-9a-f]{40}$ ]]; then
    # Not a branch this workflow made (for example an older 12-character name); leave it alone.
    continue
  fi
  if [[ "$(behind_by "$other" "$sha")" == "0" ]]; then
    supersede="${supersede:+$supersede }${number}"
  else
    result false "open pull request #${number} pins ${other}, which is not an ancestor of ${sha}"
  fi
done < <(jq -r '.[] | select(.state == "open") | "\(.number)\t\(.ref)"' <<<"$prs")

branch_sha=$(gh api "repos/${ha_repo}/git/ref/heads/${branch}" --jq '.object.sha' 2>/dev/null || true)
if [[ ! "$branch_sha" =~ ^[0-9a-f]{40}$ ]]; then
  branch_sha=""
fi

result true "ready to propose ${sha}"
