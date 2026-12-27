# Install a package

A user installs a package from the repository, runs it, and can remove it again.

## Sub-features

- `install-qualified` installs with `ummitos/<name>`.
- `install-run` runs the installed program.
- `install-remove` removes it.

## How to get to it (user POV)

- Run `sudo pacman -S ummitos/<name>` after a sync.
- Run `sudo pacman -Rns <name>`.

## Driving it with verify.sh

Preconditions: `$V build "$R" fixture` for `local`. For `published`, at least one published package.

- **Install, run, remove.** `$V pacman "$R" local install 'pacman -Sy; pacman -S --noconfirm ummitos/verify-fixture; verify-fixture; pacman -Rns --noconfirm verify-fixture; test ! -e /usr/bin/verify-fixture'`. The program prints `fixture ok` and the transcript ends with `exit=0`.
- **Real package.** The same with its name, its own command, and `published` once it is released.

## Gotchas

- The repository has no packages yet, so the `published` journey fails with `target not found`. Report that. Do not count the fixture as proof of the release.
- After a removal `command -v` still prints the path, because bash remembers it. Test the file instead.
- A package with dependencies pulls them from the live Arch mirrors with plain `-Sy`. If the image is old, run `docker pull archlinux:latest` first.
