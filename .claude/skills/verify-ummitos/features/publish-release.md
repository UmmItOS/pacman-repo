# Publish a release

A push to `main` that touches a `PKGBUILD`, `build.sh` or the workflow builds the repository and updates the one GitHub release users sync from.

## Sub-features

- `publish-run` builds and uploads without errors.
- `publish-release` keeps the `repo` release as the latest one, not a pre-release.
- `publish-sync` serves the new database to pacman.

## How to get to it (user POV)

- Push to `main`.
- Choose `Run workflow` on the `publish` workflow in GitHub Actions.
- Open the `Preview` release page.

## Driving it with verify.sh

Preconditions: `gh` is logged in. A push or a manual run changes the public release, so get the user's approval first. Without it, check the last run only.

- **Last run.** `gh run list -R UmmItOS/pacman-repo --workflow publish.yml --limit 1 | tee "$R/evidence/run.txt"`. The run is `completed` and `success`.
- **Release.** `gh release view repo -R UmmItOS/pacman-repo --json isPrerelease,isDraft,assets --jq '{isPrerelease,isDraft,assets:[.assets[].name]}' | tee "$R/evidence/release.json"`. Both flags are `false`, and the assets include `ummitos.db` and `ummitos.files`.
- **Sync.** Drive `published` in [Sync the repository](./sync-repository.md). It lists every package that was just released.

## Gotchas

- A documentation change does not start the workflow. Compare the run's commit with the last one that touched its trigger paths, not with `main`.
- The release page's date and tag commit stay at the first publish. Look at the asset times.
- Old package files stay in the release after a bump or a removal. Trust the database, not the asset list.
