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

1. Takes a Cartography commit SHA from a manual run (**Actions → Prepare Cartography add-on update → Run workflow**), from a `repository_dispatch` event of type `cartography-main-green` (`client_payload.sha`), or, on the daily schedule or a manual run without a SHA, the current head of Cartography `main`.
2. Checks through the GitHub API that the commit is on Cartography `main` and that its required checks (`Go, JavaScript, and CSS checks`, `Docker and browser smoke tests`, `Home Assistant test add-on build and smoke test`) succeeded.
3. Skips the run when `main` already pins that commit, when the commit is not newer than the current pin, or when its branch `auto/cartography-<first 12 characters of the SHA>` already exists, so the same commit never gets a second PR.
4. Runs `scripts/pin-cartography.sh <sha>`, which sets `ARG CARTOGRAPHY_REF` in `cartography/Dockerfile` and bumps the patch version in `cartography/config.yaml` (for example `1.1.8` to `1.1.9`). The test add-on is not changed.
5. Opens a PR that links the source commit and the compare view from the previous pin, then closes older open `auto/cartography-*` PRs as superseded.

The same scripts work locally: `scripts/verify-cartography-commit.sh <sha>` (needs `gh` and `jq`) and `scripts/pin-cartography.sh <sha>`.

### Credentials

- **Nothing is required on the Cartography side.** The scheduled run pulls the main head, and Cartography is public, so the default `GITHUB_TOKEN` can read its commits and checks.
- **Repository setting:** for PRs opened with the default token, enable **Settings → Actions → General → Allow GitHub Actions to create and approve pull requests**. The workflow never approves anything.
- **`HA_UPDATE_TOKEN` (recommended)**, an Actions secret in this repository. Pushes and PRs made with the default `GITHUB_TOKEN` do not start other workflows, so without this token `validate.yml` is dispatched separately on the update branch. Use a fine-grained personal access token (or a GitHub App installation token) limited to **only `jimboradley/cartography-home-assistant`**, with **Contents: Read and write** and **Pull requests: Read and write**. Then the PR's validation workflows run normally.
- **`HA_DISPATCH_TOKEN` (optional)**, an Actions secret in the Cartography repository. It is used only by Cartography's `notify-home-assistant.yml` to send `cartography-main-green` right after CI succeeds on `main`, instead of waiting for the daily schedule. Use a fine-grained token limited to **only `jimboradley/cartography-home-assistant`** with **Contents: Read and write** (the permission GitHub requires for `repository_dispatch`). Without it, that workflow does nothing.

## License and attribution

Cartography is a derivative of Koffan by Artur Witoś ([PanSalut](https://github.com/PanSalut/Koffan)). The upstream MIT License with Commons Clause is retained. The Commons Clause restriction remains in force; this is not an unrestricted MIT-only project. See [LICENSE](https://github.com/jimboradley/Cartography/blob/main/LICENSE) in the application repository.
