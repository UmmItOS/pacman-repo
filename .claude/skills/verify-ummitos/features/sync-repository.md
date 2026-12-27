# Sync the repository

A user adds the README snippet to `/etc/pacman.conf`, syncs, and sees what the repository offers.

## Sub-features

- `sync-db` downloads the package list.
- `sync-list` lists the packages.
- `sync-files` downloads the file list for `pacman -F`.

## How to get to it (user POV)

- Add the snippet from the README, then run `sudo pacman -Sy`.
- Run `pacman -Sl ummitos`.
- Run `sudo pacman -Fy`.

## Driving it with verify.sh

Preconditions: for `local`, a finished `$V build "$R"`. For `published`, network access.

- **Published release.** `$V pacman "$R" published sync 'pacman -Sy; pacman -Sl ummitos; pacman -Fy'`. `ummitos downloading...` appears after both syncs, and the transcript ends with `exit=0`.
- **Local build.** `$V pacman "$R" local sync-local 'pacman -Sy; pacman -Sl ummitos; pacman -Fy'`. Same result, and the list matches the packages in the build.

## Gotchas

- `core` and `extra` sync too. Look for the `ummitos` line, not only the exit code.
- A 404 on `published` usually means the release is gone, or was flagged as a pre-release.
