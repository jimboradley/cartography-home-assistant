# Cartography for Home Assistant

A self-hosted, collaborative shopping-list app for families, packaged for Home Assistant OS.

Cartography is based on [Koffan](https://github.com/PanSalut/Koffan), with a Cartography-maintained application fork, a blue visual identity, and a dedicated Home Assistant add-on.

## Install

1. In Home Assistant, open **Settings → Apps**.
2. Open the app-store menu and choose **Repositories**.
3. Add `https://github.com/jimboradley/cartography-home-assistant`.
4. Find **Cartography** in the app store and install it.
5. Open the app's **Configuration** tab and set an initial administrator password (at least 8 characters).
6. Start the app.

Open Cartography at `http://HOME_ASSISTANT_IP:8080`.

The add-on slug is `cartography`. Changing from the former `koffan` slug creates a new Home Assistant data directory; Home Assistant does not automatically move the old app data.

## Family accounts

Multi-user mode is enabled by default. The first administrator username defaults to `admin`; its initial password is the password you set in the app configuration.

After signing in, open **Manage workspaces** and create an account for each family member. Add them to the **Home** workspace so everyone shares the household's shopping lists.

Cartography uses `APP_PASSWORD` only when creating the first administrator. Changing that app option later does not change existing account passwords. Use Cartography's account-management page to change passwords.

## Data and backups

The database is stored at `/data/shopping.db` in the app container. Home Assistant persists the app's `/data` directory and includes it in Home Assistant backups.

Back up Home Assistant before upgrades, especially when an application release includes a database migration.

## Offline/PWA support

Cartography's installable PWA and full offline page-load support require HTTPS when accessed over your home network. Plain HTTP on a LAN address does not provide the same offline behavior. The app works as a normal web app over HTTP; HTTPS/reverse-proxy setup can be added separately.

## Project structure and updates

- [Cartography application fork](https://github.com/jimboradley/Cartography) contains the application source and Cartography-specific changes.
- [Cartography Home Assistant add-on](https://github.com/jimboradley/cartography-home-assistant) contains the add-on definition, container build, and visual branding assets.
- [Upstream Koffan](https://github.com/PanSalut/Koffan) is the original project on which Cartography is based.

The production image builds from the Cartography application fork and applies the Cartography branding assets during the image build. The Home Assistant add-on slug is `cartography`.

## Automated add-on update PRs

`.github/workflows/prepare-update.yml` prepares, but never merges, a pull request that moves the production add-on to a newer Cartography commit. It:

1. Takes a Cartography commit SHA from one of three places: a manual run (**Actions → Prepare Cartography add-on update → Run workflow**), a `repository_dispatch` event of type `cartography-main-green` (`client_payload.sha`), or the current head of Cartography `main` for the daily schedule and for manual runs without a SHA.
2. Checks through the GitHub API (`scripts/verify-cartography-commit.sh`) that the commit is on Cartography `main` and that its required GitHub Actions checks succeeded: `Go, JavaScript, and CSS checks`, `Docker and browser smoke tests`, and `Home Assistant test add-on build and smoke test`. If those checks are queued or running, or not created yet while the commit's `ci.yml` push run is still queued or running, a scheduled run skips quietly and a later run picks the commit up. If that run finished without creating every required check (for example it was cancelled), or a commit older than an hour has no run at all, the commit counts as failed and the workflow run fails visibly.
3. Decides with `scripts/plan-cartography-update.sh` whether a PR is needed. Each update PR uses the branch `auto/cartography-<full 40-character SHA>`. The run does nothing when:
   - `main` already pins the commit.
   - The commit does not descend from the current pin.
   - An open PR for that commit already exists.
   - A person closed the PR for that commit. To retry, reopen that PR, or run the workflow manually with **force** checked. Force ignores closed PRs only and still never opens a second PR next to an open one.
   - An open update PR pins a commit that is not an ancestor of this one.

   A leftover branch with no PR, for example after a failed run, is rebuilt from `main`. If opening the PR fails, the workflow deletes the branch it pushed so the next run can retry.
4. Runs `scripts/pin-cartography.sh <sha>`, which sets `ARG CARTOGRAPHY_REF` in `cartography/Dockerfile` and bumps the patch version in `cartography/config.yaml` (for example `1.1.8` to `1.1.9`). The test add-on is not changed.
5. Opens a PR that links the source commit and the compare view from the previous pin. It then closes, with a comment, open update PRs whose commits are ancestors of the new one.

All three scripts also work locally (they need `gh` and `jq`); `plan-cartography-update.sh` and `pin-cartography.sh` only read or edit the working tree.

Things to know:

- Branches of superseded or closed update PRs are not deleted automatically. Delete old `auto/cartography-*` branches from time to time.
- GitHub disables scheduled workflows in a repository after 60 days without repository activity. Re-enable the workflow on the Actions page if that happens.
- `validate.yml` only runs for changes under `cartography/`, so PRs that change only this workflow or the scripts get no image build check.

### Credentials and approvals

The default setup needs **no extra secrets**, only the daily schedule. Cartography is public, so the default `GITHUB_TOKEN` can read its commits and checks.

- **Repository setting (required for the default setup):** enable **Settings → Actions → General → Allow GitHub Actions to create and approve pull requests**. The workflow never approves anything.
- In the default setup, `github-actions[bot]` opens the PR, so the owner can give it a real approving review. Pushes and PRs made with the default token do not start other workflows, so the workflow dispatches `validate.yml` on the update branch itself. That run reports on the PR's head commit. To run every `pull_request` check as well, close and reopen the PR, or push a commit to it.
- **`HA_UPDATE_TOKEN` (optional)**, an Actions secret in this repository. When it is set, the workflow pushes and opens the PR with it, so `pull_request` workflows run normally. Use a fine-grained personal access token limited to **only `jimboradley/cartography-home-assistant`**, with **Contents: Read and write** and **Pull requests: Read and write**, and an expiry date. Trade-off: the PR is then authored by the token's owner. If that is the person who must approve PRs on `main`, they cannot approve their own PR.
- **`HA_DISPATCH_TOKEN` (optional, opt-in)**, an Actions secret in the Cartography repository. Cartography's `notify-home-assistant.yml` uses it to send `cartography-main-green` as soon as CI succeeds on `main`, instead of waiting for the daily schedule. Without it, that workflow does nothing. GitHub requires **Contents: Read and write** for `repository_dispatch`, and that is effectively push access to this repository. Anyone or any workflow that can use the secret in Cartography could push here. If you enable it:
  - Limit the token to **only `jimboradley/cartography-home-assistant`**.
  - Give it a short expiry.
  - Protect `main` here so that nobody bypasses review: enable "Do not allow bypassing the above settings", which branch protection currently does not enforce for admins, or use a ruleset without bypass.

## License and attribution

Cartography is a derivative of Koffan by Artur Witoś ([PanSalut](https://github.com/PanSalut/Koffan)). The upstream MIT License with Commons Clause is retained. The Commons Clause restriction remains in force; this is not an unrestricted MIT-only project. See [LICENSE](https://github.com/jimboradley/Cartography/blob/main/LICENSE) in the application repository.
