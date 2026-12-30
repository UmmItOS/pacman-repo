---
name: verify-publish-order
description: Check with TLA+ that publishing the [ummitos] release never leaves pacman users with a package list that does not match the files. Use when changing the publish step, concurrency or job order in .github/workflows/publish.yml, or the download-or-build step in build.sh.
---

# Verify the publish order

**Promise:** once a user has synced, every package in their list can be downloaded and has the listed checksum.
**Harm:** if it breaks, `pacman -S` fails for every user until the next good publish, and re-running it does not help.

The model tries every order of steps, and every point where a run can die or a download can fail. Tests only see runs that finish.

## Run

```bash
.claude/skills/verify-publish-order/check.sh
```

It takes a few seconds and needs Java 11 or later. The first run downloads TLC 1.7.4, pinned by checksum. The script reads the `gh release` commands, the `cmp` loop, `concurrency` and the `curl` and 404 lines from the real files, so it follows a change to those by itself.

| Output | Meaning | Do |
|---|---|---|
| `ok`, exit 0 | Every promise holds | Nothing |
| `BROKEN <config>: <rule>`, exit 1 | Your change breaks a promise | Fix the change |
| `cannot check`, exit 2 | The code has a shape the model does not know | Update the model first |
| `note: ... changed since the sync commit` | Covered code changed | Compare it with the table below |

Read every result with the pstack `/statechart` skill. Give it `Publish.tla` and the `.cfg` with the name of the result, from the folder the script prints.

**Real bug or modeling error?** Walk the trace next to the code, one action per line of the table below. If each step can happen, it is a real bug. If a step cannot, fix that action in `Publish.tla`. Never weaken a rule to make it pass.

## Promises that hold

| Rule | In plain words | Breaks when you |
|---|---|---|
| `NewDbIsComplete` | A new database only appears together with every file it lists | drop the `cmp` loop |
| `FinishedReleaseIsComplete` | After a successful run, everything listed can be installed | drop the `cmp` loop |
| `SyncedUserCanDownload` | A listed package is there at every moment | drop `gh release download`, or let two runs overlap |
| `PublishedFileNeverChanges` | A published version keeps its exact bytes | drop `gh release download`, or let two runs overlap |
| `DbStaysAvailable` | `pacman -Sy` always finds a database | publish the database in a later step than the release |
| `HealthyRunsSucceed` | No run fails unless something outside our code fails | rebuild published versions, or let two runs overlap |

The model takes one thing from `gh` as given: `gh release create` with files fills a draft and publishes it last, and users cannot see a draft.

## What the model covers

| Code | In `Publish.tla` |
|---|---|
| `publish.yml`, `concurrency: publish` | `Serial`, `RunStarts` |
| `build.sh`, `fetch` | `DownloadsPublished`, and `DownloadFails` for an error other than 404 |
| `build.sh`, `makepkg -sf` | `BuildsPackage` |
| `publish.yml`, `needs: build` | `BuildJobEnds` |
| `build.sh`, a 404 from GitHub's cache for a file that was just published | `GetsOutdated404` |
| `publish.yml`, `gh release download`, `cmp` and `cp` | `DownloadsOld`. A failed `cmp` ends the run |
| `publish.yml`, `gh release create` | `CreatesRelease`, one step, because the draft is not visible |
| Runner lost, network error, cancelled run | `RunDies`. An interrupted upload leaves at most a draft, which users never see |
| `pacman -Sy` | `UserSyncs` |

Sync commit: `4c35261`

Move the sync commit forward only after you confirm that this table and `Publish.tla` describe the code at the new commit.

**Bounds:** two packages, two versions each, three workflow runs, one user.

**Not covered:** removed or split packages, versions set by `pkgver()`, `ummitos.files`, re-running an old workflow run (it could publish an older database), manual changes to the release, what GitHub's cache serves to users after a publish, and whether `makepkg` or `repo-add` work. For those last two, use `/verify-ummitos`.
