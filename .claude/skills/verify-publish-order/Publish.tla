------------------------------ MODULE Publish ------------------------------
(* How publish.yml and build.sh change the GitHub release, one step at a    *)
(* time, while users sync from it. check.sh reads all constants but Faults  *)
(* from those two files.                                                    *)
EXTENDS Naturals

CONSTANTS
    Carry,    \* publish.yml: gh release download, the new release keeps the old packages
    Compare,  \* publish.yml: cmp, stop when a published package was built again
    Serial,   \* publish.yml: concurrency: publish
    Reuse,    \* build.sh: curl a published file instead of building it
    Stop,     \* build.sh: stop on a curl error other than 404
    Faults    \* TRUE: a run can die at any step, and a download can fail or get an outdated 404

Packages == {"a", "b"}
Versions == 1..2
Runs == 1..3

\* A database lists a version and its checksum per package. The checksum is the
\* number of the run that built the file. 0 means missing.
NoDb == [p \in Packages |-> [version |-> 0, bytes |-> 0]]
NoFiles == [p \in Packages |-> [v \in Versions |-> 0]]

VARIABLES
    main,    \* pkgver-pkgrel of each package on the main branch
    files,   \* package files in the latest release: files[package][version] = checksum
    db,      \* ummitos.db in the latest release
    phase,   \* where each workflow run is
    out,     \* out/ of each run: what it built or downloaded, and what its db lists
    old,     \* old/ of each run: the packages it downloaded from the latest release
    synced   \* the database a user got from pacman -Sy
vars == <<main, files, db, phase, out, old, synced>>

Init ==
    /\ main = [p \in Packages |-> 1]
    /\ files = NoFiles
    /\ db = NoDb
    /\ phase = [r \in Runs |-> "waiting"]
    /\ out = [r \in Runs |-> NoDb]
    /\ old = [r \in Runs |-> NoFiles]
    /\ synced = NoDb

Active(r) == phase[r] \in {"build", "download", "create"}
End(r, how) ==
    /\ phase' = [phase EXCEPT ![r] = how]
    /\ out' = [out EXCEPT ![r] = NoDb]
    /\ old' = [old EXCEPT ![r] = NoFiles]

MaintainerBumps(p) ==
    /\ main[p] = 1
    /\ main' = [main EXCEPT ![p] = 2]
    /\ UNCHANGED <<files, db, phase, out, old, synced>>

RunStarts(r) ==
    /\ phase[r] = "waiting"
    /\ \A q \in 1..(r - 1) : phase[q] # "waiting" /\ (Serial => ~Active(q))
    /\ phase' = [phase EXCEPT ![r] = "build"]
    /\ out' = [out EXCEPT ![r] = [p \in Packages |-> [version |-> main[p], bytes |-> 0]]]
    /\ UNCHANGED <<main, files, db, old, synced>>

\* build.sh, body of the PKGBUILD loop, in glob order.
Current(r) == IF out[r]["a"].bytes = 0 THEN "a" ELSE "b"
Published(r) == files[Current(r)][out[r][Current(r)].version]
Building(r) == phase[r] = "build" /\ \E p \in Packages : out[r][p].bytes = 0
Gets(r, bytes) ==
    /\ out' = [out EXCEPT ![r][Current(r)].bytes = bytes]
    /\ UNCHANGED <<main, files, db, phase, old, synced>>

DownloadsPublished(r) == Building(r) /\ Reuse /\ Published(r) # 0 /\ Gets(r, Published(r))
BuildsPackage(r) == Building(r) /\ (~Reuse \/ Published(r) = 0) /\ Gets(r, r)
DownloadFails(r) ==
    /\ Faults /\ Building(r) /\ Reuse /\ Published(r) # 0
    /\ IF Stop THEN End(r, "failed") /\ UNCHANGED <<main, files, db, synced>>
       ELSE Gets(r, r)
\* GitHub can answer from its cache for minutes, so a new file can still look unpublished.
GetsOutdated404(r) == Faults /\ Building(r) /\ Reuse /\ Published(r) # 0 /\ Gets(r, r)

BuildJobEnds(r) ==
    /\ phase[r] = "build" /\ ~Building(r)
    /\ phase' = [phase EXCEPT ![r] = "download"]
    /\ UNCHANGED <<main, files, db, out, old, synced>>

\* publish.yml, gh release download and the cmp loop.
Differs(r) == \E p \in Packages :
    files[p][out[r][p].version] \notin {0, out[r][p].bytes}
DownloadsOld(r) ==
    /\ phase[r] = "download"
    /\ IF Carry /\ Compare /\ Differs(r) THEN End(r, "failed")
       ELSE /\ old' = [old EXCEPT ![r] = IF Carry THEN files ELSE NoFiles]
            /\ phase' = [phase EXCEPT ![r] = "create"]
            /\ UNCHANGED out
    /\ UNCHANGED <<main, files, db, synced>>

\* publish.yml, gh release create. The draft it fills first is not visible to users, so only
\* the last call counts. cp has put the old package over a new one with the same name.
CreatesRelease(r) ==
    /\ phase[r] = "create"
    /\ files' = [p \in Packages |-> [v \in Versions |->
           IF old[r][p][v] = 0 /\ out[r][p].version = v THEN out[r][p].bytes ELSE old[r][p][v]]]
    /\ db' = out[r]
    /\ End(r, "done")
    /\ UNCHANGED <<main, synced>>

RunDies(r) ==
    /\ Faults /\ Active(r)
    /\ End(r, "failed")
    /\ UNCHANGED <<main, files, db, synced>>

UserSyncs ==
    /\ db # NoDb /\ synced # db
    /\ synced' = db
    /\ UNCHANGED <<main, files, db, phase, out, old>>

Next ==
    \/ \E p \in Packages : MaintainerBumps(p)
    \/ \E r \in Runs :
        \/ RunStarts(r) \/ DownloadsPublished(r) \/ BuildsPackage(r) \/ DownloadFails(r)
        \/ GetsOutdated404(r) \/ BuildJobEnds(r) \/ DownloadsOld(r) \/ CreatesRelease(r)
        \/ RunDies(r)
    \/ UserSyncs

Spec == Init /\ [][Next]_vars

----------------------------------------------------------------------------
Has(list, p) == files[p][list[p].version] # 0
Matches(list, p) == files[p][list[p].version] = list[p].bytes
Idle == \A r \in Runs : ~Active(r)

\* A new database only appears together with every package it lists.
NewDbIsComplete ==
    [][db' # db => \A p \in Packages : files'[p][db'[p].version] = db'[p].bytes]_vars

\* After the newest run succeeds, everything in the database can be installed.
FinishedReleaseIsComplete ==
    \A r \in Runs :
        (Idle /\ phase[r] = "done" /\ \A q \in Runs : q > r => phase[q] = "waiting")
            => db # NoDb /\ \A p \in Packages : Matches(db, p)

\* When nothing goes wrong outside our code, no run fails.
HealthyRunsSucceed == ~Faults => \A r \in Runs : phase[r] # "failed"

\* A user who synced never gets different bytes for a listed version.
PublishedFileNeverChanges ==
    synced # NoDb => \A p \in Packages : Has(synced, p) => Matches(synced, p)

\* A user who synced can download every listed package, at any moment.
SyncedUserCanDownload == synced # NoDb => \A p \in Packages : Has(synced, p)

\* Once there is a database, pacman -Sy always finds one.
DbStaysAvailable == synced # NoDb => db # NoDb
=============================================================================
