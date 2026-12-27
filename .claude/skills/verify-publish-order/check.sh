#!/bin/bash
# Checks the release promises in Publish.tla against the current publish.yml and build.sh.
# Exit 0: as recorded in SKILL.md. 1: a promise broke or a known finding is gone. 2: could not check.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(git -C "$here" rev-parse --show-toplevel)
yml=$repo/.github/workflows/publish.yml sh=$repo/build.sh
version=1.7.4 sha=936a262061c914694dfd669a543be24573c45d5aa0ff20a8b96b23d01e050e88
stale() { echo "cannot check: $1. Update Publish.tla and check.sh to match the code." >&2; exit 2; }

# Read the design from the code. A shape this does not know stops the check.
order=
for item in $(set -f; sed -nE 's/^ *for file in (.*); do$/\1/p' "$yml" | tr -d "\"'"); do
    case $item in
    \*.pkg.tar.zst) order+='"packages", ' ;;
    ummitos.db) order+='"db", ' ;;
    ummitos.files) ;; # only pacman -F reads it
    *) stale "the upload loop has an unknown file '$item'" ;;
    esac
done
[[ $order == *packages* && $order == *db* ]] || stale "no upload loop for packages and db in publish.yml"
case $(grep -E '^ *gh release upload ' "$yml" | sed 's/^ *//') in
'gh release upload repo "$file" --clobber') clobber=TRUE ;;
'gh release upload repo "$file"') clobber=FALSE ;;
*) stale "the gh release upload command changed" ;;
esac
case $(grep 'continue$' "$yml" | sed 's/^ *//') in
'[[ $file == *.pkg.tar.zst ]] && grep -qxF "$file" <<<"$published" && continue') skip=TRUE ;;
'') skip=FALSE ;;
*) stale "the line that skips published packages changed" ;;
esac
[[ $skip == FALSE ]] || grep -qF 'select(.state == "uploaded")' "$yml" || stale "an interrupted upload would count as published"
case $(grep -A2 'concurrency:' "$yml" | grep -v '^$' | head -2 | tr '\n' ' ') in
'concurrency: publish jobs: ') serial=TRUE ;;
'') serial=FALSE ;;
*) stale "the concurrency setting changed" ;;
esac
case $(grep -v '^ *#' "$sh" | grep curl | sed 's/^ *//') in
'status=$(curl -fsSL --retry 3 -o "out/$1" -w '"'%{http_code}'"' "$url/$1") && return') reuse=TRUE ;;
'') reuse=FALSE ;;
*) stale "the curl line in build.sh changed" ;;
esac
case $(grep -A2 '404 ]]' "$sh" | sed 's/^ *//; s/^echo .*/echo/' | tr '\n' ' ') in
'[[ $status == 404 ]] && return 1 echo exit 1 ') stop=TRUE ;;
'') stop=FALSE ;;
*) stale "the 404 check in build.sh changed" ;;
esac
echo "from the code: order=<<${order%, }>> skip=$skip clobber=$clobber serial=$serial reuse=$reuse stop=$stop"

sync=$(sed -n 's/^Sync commit: `\(.*\)`$/\1/p' "$here/SKILL.md")
git -C "$repo" diff --quiet "$sync" -- "$yml" "$sh" ||
    echo "note: publish.yml or build.sh changed since the sync commit $sync. Confirm that Publish.tla still describes them."

command -v java >/dev/null || { echo "cannot check: java is missing (11 or later)" >&2; exit 2; }
jar=${XDG_CACHE_HOME:-$HOME/.cache}/tla2tools-$version.jar
[[ -f $jar ]] || { mkdir -p "${jar%/*}"; curl -fsSL -o "$jar" "https://github.com/tlaplus/tlaplus/releases/download/v$version/tla2tools.jar"; }
sha256sum --quiet -c <<<"$sha  $jar" || { echo "cannot check: $jar has the wrong checksum, delete it" >&2; exit 2; }

work=$(mktemp -d /tmp/verify-publish-order.XXXXXX)
cp "$here/Publish.tla" "$work/"
check() { # <name> <Faults> <rule>...
    local name=$1 faults=$2; shift 2
    {
        printf 'SPECIFICATION Spec\nCHECK_DEADLOCK FALSE\nCONSTANTS\n'
        printf '  UploadOrder <- Order\n  Skip = %s\n  Clobber = %s\n  Serial = %s\n  Reuse = %s\n  Stop = %s\n  Faults = %s\n' $skip $clobber $serial $reuse $stop "$faults"
        for rule; do [[ $rule == NewDbIsComplete ]] && echo "PROPERTY $rule" || echo "INVARIANT $rule"; done
    } > "$work/$name.cfg"
    mkdir "$work/$name.tmp" # TLC unpacks its modules here, so parallel runs must not share it
    (cd "$work" && java -Djava.io.tmpdir="$work/$name.tmp" -XX:+UseParallelGC -Xmx1g -cp "$jar" tlc2.TLC -workers 1 -metadir "$work/$name.states" -config "$name.cfg" Model.tla > "$name.out" 2>&1) || true
}
# A tuple cannot be written in a .cfg file, so it goes in a small module.
printf -- '---- MODULE Model ----\nEXTENDS Publish\nOrder == <<%s>>\n====\n' "${order%, }" > "$work/Model.tla"

promises_faults="NewDbIsComplete FinishedReleaseIsComplete PublishedFileNeverChanges SyncedUserCanDownload"
promises_healthy="$promises_faults HealthyRunsSucceed"
findings="healthy:DbStaysAvailable"
check promises-faults TRUE $promises_faults &
check promises-healthy FALSE $promises_healthy &
for f in $findings; do [[ $f == faults:* ]] && t=TRUE || t=FALSE; check "${f/:/-}" $t "${f#*:}" & done
wait

code=0
result() { # prints "holds", or the rule that broke
    if grep -q 'No error has been found' "$work/$1.out"; then echo holds
    else sed -nE 's/^Error: (Invariant|Action property) ([A-Za-z]+) is violated.*/\2/p' "$work/$1.out" | head -1; fi
}
rm -rf "$work"/*.tmp "$work"/*.states
echo "models, configs and traces: $work"
for name in promises-faults promises-healthy; do
    r=$(result $name)
    case $r in
    holds) echo "ok     $name: $(grep -oE '[0-9,]+ distinct states' "$work/$name.out" | tail -1)" ;;
    '') echo "ERROR  $name: TLC did not finish, see $name.out"; exit 2 ;;
    *) echo "BROKEN $name: $r"; code=1 ;;
    esac
done
((code == 0)) || exit 1 # the findings mean nothing until the promises hold again
for f in $findings; do
    name=${f/:/-} r=$(result "${f/:/-}")
    case $r in
    holds) echo "GONE   $name: this finding is fixed, move the rule to the promises"; code=1 ;;
    '') echo "ERROR  $name: TLC did not finish, see $name.out"; exit 2 ;;
    *) echo "known  $name" ;;
    esac
done
exit $code
