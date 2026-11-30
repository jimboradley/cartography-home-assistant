# Cartography for Home Assistant

A blue-branded, family-friendly version of [Koffan](https://github.com/PanSalut/Koffan), running as a separate service managed by Home Assistant OS.

Cartography keeps its own web interface, accounts, workspaces, and database. It is **not** a Home Assistant integration or sidebar panel.

## Install

1. In Home Assistant, open **Settings → Apps**.
2. Open the app-store menu and choose **Repositories**.
3. Add `https://github.com/jimboradley/cartography-home-assistant`.
4. Find **Cartography** in the app store and install it.
5. Open the app's **Configuration** tab and set an initial administrator password (at least 8 characters).
6. Start the app.

Open Cartography at `http://HOME_ASSISTANT_IP:8080`.

The Home Assistant app slug remains `koffan` so existing app data stays in the same persistent storage location when upgrading from the original Koffan package.

## Family accounts

Multi-user mode is enabled by default. The first administrator username defaults to `admin`; its initial password is the password you set in the app configuration.

After signing in, open **Manage workspaces** and create an account for each family member. Add them to the **Home** workspace so everyone shares the household's shopping lists.

Koffan uses `APP_PASSWORD` only when creating the first administrator. Changing that app option later does not change existing account passwords. Use Cartography's account-management page to change passwords.

## Data and backups

The database is stored at `/data/shopping.db` in the app container. Home Assistant persists the app's `/data` directory and includes it in Home Assistant backups.

Back up Home Assistant before upgrades, especially when an upstream release includes a database migration. See the upstream [upgrade notes](https://github.com/PanSalut/Koffan#upgrading).

## Offline/PWA support

Cartography's installable PWA and full offline page-load support require HTTPS when accessed over your home network. Plain HTTP on a LAN address does not provide the same offline behavior. The app works as a normal web app over HTTP; HTTPS/reverse-proxy setup can be added separately.

## How branding and updates work

This repository does not vendor or maintain a fork of Koffan. Each image build fetches the pinned upstream Koffan release, applies a small branding patch (blue accent colors, Cartography name, and replacement logo/icon), then builds the original application.

The upstream version is pinned in `koffan/Dockerfile` using `KOFFAN_REF`. Updating Koffan means changing that pin and checking the branding patch against the new release. Shopping-list logic, accounts, database migrations, and synchronization remain upstream code.

- [Koffan source and documentation](https://github.com/PanSalut/Koffan)
- [Koffan releases](https://github.com/PanSalut/Koffan/releases)
- [Koffan license](https://github.com/PanSalut/Koffan/blob/main/LICENSE)

Koffan is licensed under MIT with Commons Clause; review the upstream license for its terms.
