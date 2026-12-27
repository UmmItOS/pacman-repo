# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

The `[ummitos]` pacman repository: Arch Linux `PKGBUILD`s that GitHub Actions builds and serves from GitHub Releases. Each package lives in `<category>/<name>/`. There are no packages yet.

- `pen-packages/` — penetration testing, security, and forensics tools (not present yet).
- `core-packages/` — reserved for core system packages (not present yet).

## Publishing

- A push to `main` that touches a `PKGBUILD` runs `.github/workflows/publish.yml`: `build.sh` builds into `out/`, then the files go to the `repo` release.
- Bump `pkgver` or `pkgrel` on every PKGBUILD change. `build.sh` reuses a version that is already published.
- Never flag the release as a pre-release: users' `Server` URL is `releases/latest/download`, which skips those.
- The db file name must match the `[ummitos]` section name in `pacman.conf`.

## Commands

```bash
# Build + install a single package (run from inside its directory)
cd <category>/<name>
makepkg -si

# Regenerate .SRCINFO after editing a PKGBUILD (required, keep it in sync)
makepkg --printsrcinfo > .SRCINFO

# Refresh source checksums after bumping pkgver/source
updpkgsums

# Build the whole repository into out/, as CI does
./build.sh

# Remove build artifacts (pkg/, src/, tarballs). -a recurses all packages, -d dry-run
./cleanup.sh <dir>
./cleanup.sh -a
```

## Package conventions

Each package directory contains exactly a `PKGBUILD` and a `.SRCINFO`. When adding or changing a package:

- Maintainer line is `# Maintainer: UmmIt <git@ummit.dev>`.
- `source=` pulls a versioned upstream tarball; `sha256sums=` must match (use `updpkgsums`).
- `.SRCINFO` is generated, not hand-edited — regenerate it whenever the PKGBUILD changes.
- Kali-sourced packages extract into `$pkgname-kali-$pkgver-0kali1`, not the usual `$pkgname-$pkgver` — mind the `cd` path in `build`/`check`/`package`.
- `check()` is intentionally minimal or skipped where upstream tests are slow/absent; don't add heavy test runs.
