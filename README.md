# Koffan for Home Assistant

Run the official [Koffan](https://github.com/PanSalut/Koffan) shopping-list application as a separate service managed by Home Assistant OS.

Koffan keeps its own web interface, accounts, workspaces, and database. This is **not** a Home Assistant integration or sidebar panel.

## Install

1. In Home Assistant, open **Settings → Apps**.
2. Open the app-store menu and choose **Repositories**.
3. Add `https://github.com/jimboradley/koffan-home-assistant`.
4. Find **Koffan** in the app store and install it.
5. Open the app's **Configuration** tab and set an initial administrator password (at least 8 characters).
6. Start the app.

Open Koffan at `http://HOME_ASSISTANT_IP:8080`.

The app is exposed directly on port 8080. It is not embedded in the Home Assistant sidebar or routed through Home Assistant ingress.

## Family accounts

Multi-user mode is enabled by default. The first administrator username defaults to `admin`; its initial password is the password you set in the app configuration.

After signing in, open **Manage workspaces** and create an account for each family member. Add them to the **Home** workspace so everyone shares the household's shopping lists.

Koffan uses `APP_PASSWORD` only when creating the first administrator. Changing that app option later does not change existing account passwords. Use Koffan's account-management page to change passwords.

## Data and backups

The database is stored at `/data/shopping.db` in the app container. Home Assistant persists the app's `/data` directory and includes it in Home Assistant backups.

Back up Home Assistant before upgrades, especially when an upstream release includes a database migration. See the upstream [upgrade notes](https://github.com/PanSalut/Koffan#upgrading).

## Offline/PWA support

Koffan's installable PWA and full offline page-load support require HTTPS when accessed over your home network. Plain HTTP on a LAN address does not provide the same offline behavior. The app works as a normal web app over HTTP; HTTPS/reverse-proxy setup can be added separately.

## Upstream

- [Koffan source and documentation](https://github.com/PanSalut/Koffan)
- [Koffan releases](https://github.com/PanSalut/Koffan/releases)
- [Koffan license](https://github.com/PanSalut/Koffan/blob/main/LICENSE)

This repository packages the upstream container without modifying Koffan's application source. Koffan is licensed under MIT with Commons Clause; review the upstream license for its terms.
