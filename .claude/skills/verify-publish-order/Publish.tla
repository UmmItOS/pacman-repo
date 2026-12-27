------------------------------ MODULE Publish ------------------------------
(* How publish.yml and build.sh change the GitHub release, one step at a    *)
(* time, while users sync from it. check.sh reads all constants but Faults  *)
(* from those two files.                                                    *)
EXTENDS Naturals, Sequences

CONSTANTS
    UploadOrder,  \* publish.yml: the "for file in ..." loop, "packages" and "db"
    Skip,         \* publish.yml: the loop skips a package that is already published
    Clobber,      \* publish.yml: gh release upload ... --clobber
    Serial,       \* publish.yml: concurrency: publish
    Reuse,        \* build.sh: curl a published file instead of building it
    Stop,         \* build.sh: stop on a curl error other than 404
    Faults        \* TRUE: a run can die at any step and a download can fail

Packages == {"a", "b"}
Versions == 1..2
Runs == 1..3

\* A database lists a version and its checksum per package. The checksum is the
\* number of the run that built the file. 0 means missing.
NoDb == [p \in Packages |-> [version |-> 0, bytes |-> 0]]

VARIABLES
    main,    \* pkgver-pkgrel of each package on the main branch
    files,   \* package files in the release: files[package][version] = checksum
    db,      \* ummitos.db in the release
    phase,   \* where each workflow run is
    out,     \* out/ of each run: what it built or downloaded, and what its db lists
    todo,    \* files the upload loop of each run still has to do
    synced   \* the database a user got from pacman -Sy
vars == <<main, files, db, phase, out, todo, synced>>

RECURSIVE Expand(_)
Expand(order) ==
    IF order = <<>> THEN <<>>
    ELSE (IF Head(order) = "packages" THEN <<"a", "b">> ELSE <<Head(order)>>)
         \o Expand(Tail(order))

Init ==
    /\ main = [p \in Packages |-> 1]
    /\ files = [p \in Packages |-> [v \in Versions |-> 0]]
    /\ db = NoDb
    /\ phase = [r \in Runs |-> "waiting"]
    /\ out = [r \in Runs |-> NoDb]
    /\ todo = [r \in Runs |-> <<>>]
    /\ synced = NoDb

Active(r) == phase[r] \in {"build", "look", "upload"}
End(r, how) ==
    /\ phase' = [phase EXCEPT ![r] = how]
    /\ out' = [out EXCEPT ![r] = NoDb]
    /\ todo' = [todo EXCEPT ![r] = <<>>]

MaintainerBumps(p) ==
    /\ main[p] = 1
    /\ main' = [main EXCEPT ![p] = 2]
    /\ UNCHANGED <<files, db, phase, out, todo, synced>>

RunStarts(r) ==
    /\ phase[r] = "waiting"
    /\ \A q \in 1..(r - 1) : phase[q] # "waiting" /\ (Serial => ~Active(q))
    /\ phase' = [phase EXCEPT ![r] = "build"]
    /\ out' = [out EXCEPT ![r] = [p \in Packages |-> [version |-> main[p], bytes |-> 0]]]
    /\ todo' = [todo EXCEPT ![r] = Expand(UploadOrder)]
    /\ UNCHANGED <<main, files, db, synced>>

\* build.sh, body of the PKGBUILD loop, in glob order.
Current(r) == IF out[r]["a"].bytes = 0 THEN "a" ELSE "b"
Published(r) == files[Current(r)][out[r][Current(r)].version]
Building(r) == phase[r] = "build" /\ out[r][Current(r)].bytes = 0
Gets(r, bytes) ==
    /\ out' = [out EXCEPT ![r][Current(r)].bytes = bytes]
    /\ UNCHANGED <<main, files, db, phase, todo, synced>>

DownloadsPublished(r) == Building(r) /\ Reuse /\ Published(r) # 0 /\ Gets(r, Published(r))
BuildsPackage(r) == Building(r) /\ (~Reuse \/ Published(r) = 0) /\ Gets(r, r)
DownloadFails(r) ==
    /\ Faults /\ Building(r) /\ Reuse /\ Published(r) # 0
    /\ IF Stop THEN End(r, "failed") /\ UNCHANGED <<main, files, db, synced>>
       ELSE Gets(r, r)

BuildJobEnds(r) ==
    /\ phase[r] = "build" /\ \A p \in Packages : out[r][p].bytes # 0
    /\ phase' = [phase EXCEPT ![r] = "look"]
    /\ UNCHANGED <<main, files, db, out, todo, synced>>

\* publish.yml, body of the upload loop. gh deletes and uploads in two API calls.
Item(r) == Head(todo[r])
InRelease(r) == IF Item(r) = "db" THEN db # NoDb ELSE files[Item(r)][out[r][Item(r)].version] # 0
Put(r, isUpload) ==
    IF Item(r) = "db"
    THEN db' = (IF isUpload THEN out[r] ELSE NoDb) /\ UNCHANGED files
    ELSE /\ files' = [files EXCEPT ![Item(r)][out[r][Item(r)].version] =
                          IF isUpload THEN out[r][Item(r)].bytes ELSE 0]
         /\ UNCHANGED db

Skips(r) == Skip /\ Item(r) # "db" /\ InRelease(r)

SkipsPublished(r) ==
    /\ phase[r] = "look" /\ Skips(r)
    /\ IF Len(todo[r]) = 1 THEN End(r, "done")
       ELSE todo' = [todo EXCEPT ![r] = Tail(@)] /\ UNCHANGED <<phase, out>>
    /\ UNCHANGED <<main, files, db, synced>>
DeletesOldAsset(r) ==
    /\ phase[r] = "look" /\ InRelease(r) /\ ~Skips(r) /\ Clobber
    /\ Put(r, FALSE)
    /\ phase' = [phase EXCEPT ![r] = "upload"]
    /\ UNCHANGED <<main, out, todo, synced>>
FindsNoOldAsset(r) ==
    /\ phase[r] = "look" /\ ~InRelease(r)
    /\ phase' = [phase EXCEPT ![r] = "upload"]
    /\ UNCHANGED <<main, files, db, out, todo, synced>>
UploadsAsset(r) ==
    /\ phase[r] = "upload" /\ ~InRelease(r)
    /\ Put(r, TRUE)
    /\ IF Len(todo[r]) = 1 THEN End(r, "done")
       ELSE /\ todo' = [todo EXCEPT ![r] = Tail(@)]
            /\ phase' = [phase EXCEPT ![r] = "look"]
            /\ UNCHANGED out
    /\ UNCHANGED <<main, synced>>
GitHubRefusesDuplicate(r) ==
    /\ phase[r] = "upload" \/ (phase[r] = "look" /\ ~Clobber)
    /\ InRelease(r) /\ (phase[r] = "look" => ~Skips(r))
    /\ End(r, "failed")
    /\ UNCHANGED <<main, files, db, synced>>

RunDies(r) ==
    /\ Faults /\ Active(r)
    /\ End(r, "failed")
    /\ UNCHANGED <<main, files, db, synced>>

UserSyncs ==
    /\ db # NoDb /\ synced # db
    /\ synced' = db
    /\ UNCHANGED <<main, files, db, phase, out, todo>>

Next ==
    \/ \E p \in Packages : MaintainerBumps(p)
    \/ \E r \in Runs : RunStarts(r)
    \/ \E r \in Runs : DownloadsPublished(r)
    \/ \E r \in Runs : BuildsPackage(r)
    \/ \E r \in Runs : DownloadFails(r)
    \/ \E r \in Runs : SkipsPublished(r)
    \/ \E r \in Runs : BuildJobEnds(r)
    \/ \E r \in Runs : DeletesOldAsset(r)
    \/ \E r \in Runs : FindsNoOldAsset(r)
    \/ \E r \in Runs : UploadsAsset(r)
    \/ \E r \in Runs : GitHubRefusesDuplicate(r)
    \/ \E r \in Runs : RunDies(r)
    \/ UserSyncs

Spec == Init /\ [][Next]_vars

----------------------------------------------------------------------------
Has(list, p) == files[p][list[p].version] # 0
Matches(list, p) == files[p][list[p].version] = list[p].bytes
Idle == \A r \in Runs : ~Active(r)

\* A database is only uploaded once every package it lists is there and matches.
NewDbIsComplete == [][db' # db /\ db' # NoDb => \A p \in Packages : Matches(db', p)]_vars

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
