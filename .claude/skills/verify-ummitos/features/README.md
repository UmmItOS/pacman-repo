# [ummitos] verification map

The maintained list of what users and maintainers can do with this repository, and how to prove each one works.

## Baseline preconditions

- `V` and `R` are set as in [SKILL.md](../SKILL.md), and `$V doctor` exits 0.
- Never edit `/etc/pacman.conf` or run `pacman` as root on the host.

## Proof and skip reporting

- Name the feature ID, and whether the source was `local` or `published`, with every artifact.
- Report a path you could not drive with the command you tried and the precondition that was missing.

## Features

- [Sync the repository](./sync-repository.md): add the snippet, sync, list.
- [Install a package](./install-package.md): install, run, remove.
- [Build the repository](./build-repository.md): `build.sh`, reuse of published versions, version bumps.
- [Publish a release](./publish-release.md): the workflow and the release it updates.

Not mapped: `cleanup.sh`.
