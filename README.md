# Cartography for Home Assistant

A self-hosted, collaborative shopping-list app for families and shared households, packaged for Home Assistant OS.

Cartography is based on [Koffan](https://github.com/PanSalut/Koffan), with a Cartography-maintained application fork, a blue visual identity, and a dedicated Home Assistant add-on.

## Install

1. In Home Assistant, open **Settings → Apps**.
2. Open the app-store menu and choose **Repositories**.
3. Add `https://github.com/jimboradley/cartography-home-assistant`.
4. Find **Cartography** in the app store and install it.
5. Start the app.
6. Open Cartography at `http://HOME_ASSISTANT_IP:8080` and create the administrator password on the first-run setup screen.

The add-on slug is `cartography`. Changing from the former `koffan` slug creates a new Home Assistant data directory; Home Assistant does not automatically move the old app data.

## Authentication and family accounts

New Home Assistant installations use Cartography's in-app, single-user first-run setup. Create the initial password in Cartography itself; use the application's Settings to change it later. The password is stored in the Cartography database and remains available across add-on restarts and upgrades.

The add-on no longer exposes `APP_PASSWORD` as a configuration option. For compatibility, its startup script still passes through an `APP_PASSWORD` value if it is present in an older installation's persisted `/data/options.json`. Upstream Cartography uses that value only for its one-time legacy single-user credential migration; once a database credential exists, changing or retaining the old option cannot overwrite it.

Existing installations keep their persisted `MULTI_USER` setting and account database. The default for new installations is single-user mode so that the in-app first-run setup is available. Existing multi-user installations with an administrator already created continue to authenticate against their stored accounts; the legacy option is not used to change existing account passwords.

Before upgrading an existing installation, make a Home Assistant backup. Do not delete or reset the add-on's data directory during this transition. If an older single-user installation's legacy password is no longer present in its persisted options, restore the old option from a backup before starting the upgraded add-on so upstream can complete its one-time migration.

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

### Automated release channels

The **Cartography Test** add-on tracks the latest commit on Cartography `main`, but publishes it only after the three required upstream CI checks pass and the test add-on image builds and passes its smoke test. A new test version uses standard SemVer with a timestamp-derived patch number, monotonically incremented when necessary so Home Assistant recognizes each update. When the `HA_UPDATE_TOKEN` secret is configured, the workflow commits the test pin directly to this repository's `main`; it does not open an update PR. Without the secret, it builds and smoke-tests but warns that publication was skipped.

The **production Cartography** add-on tracks the latest SemVer release tag reachable from Cartography `main` and continues to use a reviewed update PR. Stable release processing is independent of the development-head CI gate, so a failing upstream `main` does not block a valid tagged stable release.

Direct test-channel publishing requires the `HA_UPDATE_TOKEN` Actions secret in this repository. Set it to a short-lived fine-grained personal access token limited to this repository with **Contents: Read and write**. The token must belong to an administrator who can bypass the current `main` branch protection; do not enable administrator enforcement unless an explicit bypass is configured for the publishing identity. The workflow uses this token only for the test-channel commit.

The optional `HA_DISPATCH_TOKEN` in the Cartography application repository can trigger the HA workflow immediately after upstream CI succeeds. Without it, the HA workflow's five-minute schedule discovers the new commit.

## License and attribution

Cartography is a derivative of Koffan by Artur Witoś ([PanSalut](https://github.com/PanSalut/Koffan)). The upstream MIT License with Commons Clause is retained. The Commons Clause restriction remains in force; this is not an unrestricted MIT-only project. See [LICENSE](https://github.com/jimboradley/Cartography/blob/main/LICENSE) in the application repository.
