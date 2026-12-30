# Publish a release

A push to `main` that touches a `PKGBUILD`, `build.sh` or the workflow builds the repository and publishes it as a new GitHub release, which becomes the one users sync from.

## Sub-features

- `publish-run` builds and uploads without errors.
- `publish-release` makes a new `repo-<date>-<time>` release the latest one, not a pre-release or draft.
- `publish-sync` serves the new database to pacman.

## How to get to it (user POV)

- Push to `main`.
- Choose `Run workflow` on the `publish` workflow in GitHub Actions.
- Open the latest release page.

## Driving it with verify.sh

Preconditions: `gh` is logged in. A push or a manual run changes the public release, so get the user's approval first. Without it, check the last run only.

- **Last run.** `gh run list -R UmmItOS/pacman-repo --workflow publish.yml --limit 1 | tee "$R/evidence/run.txt"`. The run is `completed` and `success`.
- **Release.** `gh release view -R UmmItOS/pacman-repo --json tagName,isPrerelease,isDraft,assets --jq '{tagName,isPrerelease,isDraft,assets:[.assets[].name]}' | tee "$R/evidence/release.json"`. Without a tag, `gh` shows the latest release. Its tag has the time of the last run, both flags are `false`, and the assets include `ummitos.db` and `ummitos.files`.
- **Sync.** Drive `published` in [Sync the repository](./sync-repository.md). It lists every package that was just released.

## Gotchas

- A documentation change does not start the workflow. Compare the run's commit with the last one that touched its trigger paths, not with `main`.
- GitHub's cache can serve the previous release, or a 404 for a new package, for some minutes after a run. Wait and try again before you call it broken.
- Every release also carries the old package files, after a bump or a removal too. Trust the database, not the asset list.
