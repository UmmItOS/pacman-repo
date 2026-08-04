# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A collection of Arch Linux `PKGBUILD` packages for UmmItOS — tools not (well) covered by the AUR, so they're maintained here. Each package lives in its own directory under a category and is built with standard Arch packaging tooling.

- `pen-packages/` — penetration testing, security, and forensics tools (e.g. `bruteforce-luks`, `pdfid`).
- `core-packages/` — reserved for core system packages (not present yet).

## Commands

```bash
# Build + install a single package (run from inside its directory)
cd pen-packages/<name>
makepkg -si

# Regenerate .SRCINFO after editing a PKGBUILD (required, keep it in sync)
makepkg --printsrcinfo > .SRCINFO

# Refresh source checksums after bumping pkgver/source
updpkgsums

# Remove build artifacts (pkg/, src/, tarballs). -a recurses all packages, -d dry-run
./cleanup.sh <dir>
./cleanup.sh -a
```

## Package conventions

Each package directory contains exactly a `PKGBUILD` and a `.SRCINFO`. When adding or changing a package:

- Maintainer line is `# Maintainer: UmmIt <git@ummit.dev>`.
- `source=` pulls a versioned upstream tarball; `sha256sums=` must match (use `updpkgsums`).
- `.SRCINFO` is generated, not hand-edited — regenerate it whenever the PKGBUILD changes.
- Kali-sourced packages (e.g. `pdfid`) extract into `$pkgname-kali-$pkgver-0kali1`, not the usual `$pkgname-$pkgver` — mind the `cd` path in `build`/`check`/`package`.
- `check()` is intentionally minimal or skipped where upstream tests are slow/absent; don't add heavy test runs.
