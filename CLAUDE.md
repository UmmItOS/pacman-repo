# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

The `[ummitos]` pacman repository for UmmItOS: Arch Linux `PKGBUILD`s that GitHub Actions builds for `x86_64` and serves, unsigned, from GitHub Releases. The only package so far is `core-packages/apple-fonts`, which ships a download script because Apple does not allow redistributing its fonts.

Packages live in `<category>/<name>/`. Planned categories: `pen-packages/` (penetration testing, security, forensics) and `core-packages/` (core system packages).

## Commands

```bash
# Build + install one package (from inside its directory)
makepkg -si

# After editing a PKGBUILD: refresh checksums, then regenerate .SRCINFO
updpkgsums
makepkg --printsrcinfo > .SRCINFO

# Build the whole repository into out/, as CI does
./build.sh

# Lint
shellcheck build.sh core-packages/apple-fonts/get-sf-pro.sh

# Remove build artifacts from package directories (-a all, -d dry run, -f no prompt)
./cleanup.sh -a
```

There is no test suite. To check that pacman can read the result of `./build.sh`, without root and without touching the system database:

```bash
T=$(mktemp -d); mkdir "$T/db"
printf '[options]\nArchitecture = auto\n[ummitos]\nSigLevel = Optional\nServer = file://%s/out\n' "$PWD" > "$T/pacman.conf"
fakeroot pacman -Sy --config "$T/pacman.conf" --dbpath "$T/db" --logfile /dev/null --disable-sandbox
pacman -Sl ummitos --config "$T/pacman.conf" --dbpath "$T/db"
```

## How publishing works

A push to `main` that touches a `PKGBUILD`, `build.sh` or the workflow runs `.github/workflows/publish.yml`. It has two jobs:

1. `build` runs `build.sh` in an Arch container. It executes upstream code, so it must never get a write token.
2. `publish` creates a new release `repo-<date>-<time>` with `out/` and every package published before. `gh` fills it as a draft and then publishes it, so users move from one complete set to the next.

Rules that follow from this:

- **Bump `pkgver` or `pkgrel` on every PKGBUILD change.** `build.sh` downloads a version that is already published instead of building it, so an unbumped change is never released.
- Never rebuild or replace a published package file: users already have its checksum. After changing `build.sh` or the workflow, run `.claude/skills/verify-publish-order/check.sh`.
- `build.sh` only finds `*/*/PKGBUILD`. Any other depth is silently skipped.
- Never edit a published release, flag it as a pre-release or draft, or create a release here for anything else. Users' `Server` URL is `releases/latest/download`.
- Old releases can be deleted by hand, but not the latest one, and not within an hour of a publish: GitHub's cache still sends users to the one before.
- `ummitos.db` must match the `[ummitos]` section name in users' `pacman.conf`.
- Deleting a package directory drops it from the database, but its old files are carried into every new release.

## Package conventions

- A package directory holds a `PKGBUILD`, its generated `.SRCINFO` and, if needed, a `<pkgname>.install` script and our own source files. Never edit `.SRCINFO` by hand.
- The first line is `# Maintainer: <name> <email>`, taken from `git config user.name` and `user.email`.
- `source=` pulls a versioned upstream tarball, or lists our own files next to the `PKGBUILD` (as `apple-fonts` does). `sha256sums=` must match either way.
- When Apple replaces the SF Pro image, check the new file, update `SHA256` in `core-packages/apple-fonts/get-sf-pro.sh`, bump `pkgver` and run `updpkgsums`.
- Kali-sourced packages extract into `$pkgname-kali-$pkgver-0kali1`, not the usual `$pkgname-$pkgver`. Mind the `cd` path in `build`/`check`/`package`.
- Keep `check()` minimal, or skip it where upstream tests are slow or absent.
