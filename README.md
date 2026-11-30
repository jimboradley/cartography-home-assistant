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

## License and attribution

Cartography is a derivative of Koffan by Artur Witoś ([PanSalut](https://github.com/PanSalut/Koffan)). The upstream MIT License with Commons Clause is retained. The Commons Clause restriction remains in force; this is not an unrestricted MIT-only project. See [LICENSE](https://github.com/jimboradley/Cartography/blob/main/LICENSE) in the application repository.
