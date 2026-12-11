# Home Assistant add-on contributor and coding-agent instructions

## Repository responsibilities

- This repository contains Cartography's Home Assistant add-on definitions, Docker packaging, startup scripts, translations, and branding assets.
- The application source of truth is the separate `jimboradley/Cartography` repository.
- `cartography/` is the production add-on; `cartography-test/` is the isolated test add-on.
- Keep production and test add-on data directories, ports, versions, and behavior separate.
- Preserve the upstream Koffan attribution and license notices included in the application image.

## Before changing packaging

1. Read the relevant add-on `config.yaml`, `Dockerfile`, and `run.sh` together.
2. Check how the production and test add-ons differ before editing either one.
3. Treat the application source ref as an explicit dependency. Do not assume that changing the application's `main` branch updates an already-built add-on image.
4. Preserve the supported Home Assistant architectures unless the task explicitly changes them.
5. Keep secrets and real household data out of build arguments, logs, fixtures, and commits.

## Source pinning and image builds

- The production add-on builds from the exact Cartography commit in `ARG CARTOGRAPHY_REF` in `cartography/Dockerfile`. Each change of that pin goes with a patch bump of `version` in `cartography/config.yaml`; `scripts/pin-cartography.sh` makes both changes, and `.github/workflows/prepare-update.yml` opens PRs with them (see README).
- The test add-on uses an explicit `CARTOGRAPHY_REF` so a test image can be reproduced.
- When preparing a test build for a particular application change, use that exact application commit SHA.
- Update the test add-on version deliberately when changing its pinned application revision.
- Do not replace a pinned test revision with a floating branch name.
- The application repository's CI also builds the test add-on against the exact commit under test. Keep that cross-repository check working when changing the test Dockerfile's build arguments or context.

## Required verification

For changes to an add-on definition, Dockerfile, startup script, or branding build:

- Build the affected add-on image.
- Start it with a disposable options file and isolated container.
- Verify the login endpoint responds.
- Inspect container logs if startup fails.
- Confirm the test add-on uses a separate host port and does not mount or reuse production data.

The repository workflows provide the baseline checks:

- `.github/workflows/validate.yml` builds the production add-on image and smoke-tests it.
- `.github/workflows/validate-test-addon.yml` builds and smoke-tests the test add-on.
- Both run `scripts/smoke-test-addon.sh IMAGE [CONTAINER_NAME] [HOST_PORT]`, which starts the image with a disposable `/data/options.json`, waits for the health check, checks that unauthenticated requests are redirected to `/login`, that a wrong password is refused and valid credentials reach the app, and that the container stops on SIGTERM. Run it locally against a built image with a unique container name and host port.

Report exactly which checks ran. A successful image build alone does not prove that the add-on starts correctly.

## Safety rules

- Never deploy to a user's Home Assistant instance without explicit approval.
- Never modify production add-on options, volumes, or database contents as part of a test.
- Do not reuse production credentials in CI or test containers.
- Keep test containers and databases disposable.
- Avoid unrelated changes to branding, translations, and add-on metadata.
- Do not weaken or remove a failing validation step simply to make CI pass.

## Git and completion

- Work on a focused branch; do not commit directly to `main`.
- Review the full diff and rerun relevant checks after fixes.
- Do not force-push shared branches.
- Do not merge without passing required checks and user authorization.
- Finish with a concise report of changed files, checks run, results, and remaining risks.
