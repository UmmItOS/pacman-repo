# UmmItOS pacman repository

Arch Linux packages for UmmItOS, built by GitHub Actions and served from GitHub Releases.

> **Preview:** the only package so far is `apple-fonts`, which downloads SF Pro from Apple when you install it.

## Usage

Add this to `/etc/pacman.conf`:

```ini
[ummitos]
SigLevel = Optional
Server = https://github.com/UmmItOS/pacman-repo/releases/latest/download
```

Then sync, list and install:

```bash
sudo pacman -Sy
pacman -Sl ummitos
sudo pacman -S ummitos/<name>
```

Packages are built for `x86_64` and are not signed yet.

If another repository has a package with the same name, pacman uses the one listed first in `pacman.conf`.

## Adding a package

1. Create `<category>/<name>/PKGBUILD`, for example `pen-packages/foo/PKGBUILD`.
2. Run `makepkg --printsrcinfo > .SRCINFO` next to it.
3. Push to `main`. The workflow builds and publishes it.

Bump `pkgver` or `pkgrel` on every change. A version that is already published is not built again.

## Building locally

```bash
git clone https://github.com/UmmItOS/pacman-repo
cd pacman-repo/<category>/<name>
makepkg -si
```

`./build.sh` builds the whole repository into `out/`. `./cleanup.sh -a` removes build artifacts from package directories.
