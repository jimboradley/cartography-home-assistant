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

### Automated release channels

The **Cartography Test** add-on tracks the latest commit on Cartography `main`, but publishes it only after the three required upstream CI checks pass and the test add-on image builds and passes its smoke test. A new test version uses standard SemVer with a timestamp-derived patch number, monotonically incremented when necessary so Home Assistant recognizes each update. When the `HA_UPDATE_TOKEN` secret is configured, the workflow commits the test pin directly to this repository's `main`; it does not open an update PR. Without the secret, it builds and smoke-tests but warns that publication was skipped.

The **production Cartography** add-on tracks the latest SemVer release tag reachable from Cartography `main` and continues to use a reviewed update PR. Stable release processing is independent of the development-head CI gate, so a failing upstream `main` does not block a valid tagged stable release.

Direct test-channel publishing requires the `HA_UPDATE_TOKEN` Actions secret in this repository. Set it to a short-lived fine-grained personal access token limited to this repository with **Contents: Read and write**. The token must belong to an administrator who can bypass the current `main` branch protection; do not enable administrator enforcement unless an explicit bypass is configured for the publishing identity. The workflow uses this token only for the test-channel commit.

The optional `HA_DISPATCH_TOKEN` in the Cartography application repository can trigger the HA workflow immediately after upstream CI succeeds. Without it, the HA workflow's five-minute schedule discovers the new commit.

## License and attribution

Cartography is a derivative of Koffan by Artur Witoś ([PanSalut](https://github.com/PanSalut/Koffan)). The upstream MIT License with Commons Clause is retained. The Commons Clause restriction remains in force; this is not an unrestricted MIT-only project. See [LICENSE](https://github.com/jimboradley/Cartography/blob/main/LICENSE) in the application repository.
