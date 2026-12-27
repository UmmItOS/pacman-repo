---
name: verify-ummitos
description: Drive the [ummitos] pacman repository the way a user does and capture proof. Use after changing build.sh, a PKGBUILD, the publish workflow or the README setup steps, and to check that the published GitHub release still works with pacman.
---

# Verify the [ummitos] pacman repository

The surface is `pacman`: a user adds the README snippet to `/etc/pacman.conf`, syncs, and installs packages. The helper does exactly that in a throwaway `archlinux:latest` container, so it never touches the host's pacman. The maintainer surface is `build.sh`, which runs on the host in a scratch copy of the working tree, uncommitted changes included.

Run everything from the repository root:

```bash
V=.claude/skills/verify-ummitos/scripts/verify.sh
```

Shell variables may not survive between tool calls. Set `V` again, and `R` to the literal path `start` printed.

## Launch

There is no server. Launch means: create a run directory and build the repository into it.

```bash
R=$($V start)          # prints /tmp/verify-ummitos.XXXXXX
$V build "$R"          # the packages that are really in the repo
$V build "$R" fixture  # the same plus one scaffolding package, verify-fixture
```

It is ready when the output has `build.sh exit=0` and lists `ummitos.db`. Each `build` starts from a fresh copy and replaces the previous one. Use `fixture` for install journeys while the repository has no packages. It exists only in the scratch copy.

Runs are isolated, so several can go side by side.

## Doctor

```bash
$V doctor
```

Read-only. Checks the tools, the docker image, the README snippet, and that both published database files download. Exit 0 means worth driving. Run it first when anything looks off.

## Drive

```bash
$V pacman "$R" <local|published> <label> '<commands>'
```

- `local` serves this run's build. `published` uses the README snippet unchanged, so it tests the real release.
- Commands run as root under `set -ex` in a new container. Join them with `;` and drop `sudo`. Installs need `--noconfirm`.
- The exit code is that of the failing or last command.

Read [features/README.md](features/README.md), then follow the file for the feature you changed.

## Evidence

Transcripts go to `$R/evidence/<label>.txt`: the active snippet, each command, its output, and `exit=<code>`. Builds go to `build-as-is.txt` and `build-fixture.txt`.

- Prove the result, not the message: after an install run the program, after a removal check that the file is gone.
- `local` proves the build and the database. Only `published` proves the release. Do not report one as the other.
- An empty `pacman -Sl ummitos` with `exit=0` is correct while the repository has no packages.

## Cleanup

```bash
$V cleanup "$R"
```

Removes this run's containers and scratch copy. The evidence stays in `$R/evidence`. It is under `/tmp`, so copy it elsewhere to keep it past a reboot.
