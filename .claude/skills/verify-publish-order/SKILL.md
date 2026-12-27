---
name: verify-publish-order
description: Check with TLA+ that publishing the [ummitos] release never leaves pacman users with a package list that does not match the files. Use when changing the upload loop, --clobber, concurrency or job order in .github/workflows/publish.yml, or the download-or-build step in build.sh.
---

# Verify the publish order

**Promise:** once a user has synced, every package in their list can be downloaded and has the listed checksum.
**Harm:** if it breaks, `pacman -S` fails for every user until the next good publish, and re-running it does not help.

The model tries every order of steps, and every point where a run can die or a download can fail. Tests only see runs that finish.

## Run

```bash
.claude/skills/verify-publish-order/check.sh
```

It takes a few seconds and needs Java 11 or later. The first run downloads TLC 1.7.4, pinned by checksum. The script reads the upload order, `--clobber`, `concurrency` and the `curl` line from the real files, so it follows a change to those by itself.

| Output | Meaning | Do |
|---|---|---|
| `ok` and `known`, exit 0 | As recorded here | Nothing |
| `BROKEN <config>: <rule>`, exit 1 | Your change breaks a promise | Fix the change |
| `GONE`, exit 1 | A known finding no longer happens | Move its rule to `promises_*` in `check.sh` and delete it below |
| `cannot check`, exit 2 | The code has a shape the model does not know | Update the model first |
| `note: ... changed since the sync commit` | Covered code changed | Compare it with the table below |

Read every result with the pstack `/statechart` skill. Give it `Model.tla` and the `.cfg` with the name of the result, from the folder the script prints.

**Real bug or modeling error?** Walk the trace next to the code, one action per line of the table below. If each step can happen, it is a real bug. If a step cannot, fix that action in `Publish.tla`. Never weaken a rule to make it pass.

## Promises that hold

| Rule | In plain words | Breaks when you |
|---|---|---|
| `NewDbIsComplete` | A new database is uploaded only after every file it lists | upload `ummitos.db` first, or let two runs overlap |
| `FinishedReleaseIsComplete` | After a successful run, everything listed can be installed | skip packages that are already in the release, but still rebuild after a failed download |
| `HealthyRunsSucceed` | No run fails unless something outside our code fails | drop `--clobber` |
| `PublishedFileNeverChanges`, without faults | A published version keeps its exact bytes | rebuild published versions |

## Known findings

These break in the current code. Do not hide them.

- `healthy-SyncedUserCanDownload`: every publish deletes and re-uploads packages that did not change. In between, a download gives 404.
- `faults-IdleReleaseKeepsPackages`: if the run dies in between, the package stays missing until the next good publish.
- `faults-PublishedFileNeverChanges`: `build.sh` treats every `curl` error as "not published". After a server error it rebuilds the same version with other bytes, and users who synced earlier cannot install it until they sync again.
- `healthy-DbStaysAvailable`: replacing `ummitos.db` also deletes it first, so `pacman -Sy` can fail for a moment. GitHub has no atomic replace.

The fix for the first three needs both parts: skip uploading a package that is already in the release, **and** stop `build.sh` on any `curl` error other than 404. Skipping alone breaks `FinishedReleaseIsComplete`: a rebuilt package would be listed but never uploaded.

## What the model covers

| Code | In `Publish.tla` |
|---|---|
| `publish.yml`, `concurrency: publish` | `Serial`, `RunStarts` |
| `build.sh`, `curl ... && continue` | `DownloadsPublished`, `DownloadFailsSoBuilds` |
| `build.sh`, `makepkg -sf` | `BuildsPackage` |
| `publish.yml`, `needs: build` | `BuildJobEnds` |
| `publish.yml`, `for file in ...` | `UploadOrder` |
| `publish.yml`, `gh release upload --clobber` | `DeletesOldAsset` or `FindsNoOldAsset`, then `UploadsAsset`. `gh` makes two API calls |
| Runner lost, network error, cancelled run | `RunDies` |
| `pacman -Sy` | `UserSyncs` |

Sync commit: `50e0248`

Move the sync commit forward only after you confirm that this table and `Publish.tla` describe the code at the new commit.

**Bounds:** two packages, two versions each, three workflow runs, one user.

**Not covered:** removed or split packages, `ummitos.files`, re-running an old workflow run (it could publish an older database), manual changes to the release, GitHub's own caching, and whether `makepkg` or `repo-add` work. For those last two, use `/verify-ummitos`.
