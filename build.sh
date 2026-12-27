#!/bin/bash
# Build every <category>/<name>/PKGBUILD into out/ and index it as the [ummitos] pacman repo.
set -euo pipefail
shopt -s nullglob
cd "$(dirname "$0")"

url=https://github.com/UmmItOS/pacman-repo/releases/latest/download
export PKGDEST=$PWD/out
rm -rf out && mkdir out

for pkgbuild in */*/PKGBUILD; do
    pushd "${pkgbuild%/*}" >/dev/null
    files=$(makepkg --packagelist)
    for file in $files; do
        name=${file##*/}
        # Reuse the published file: a rebuild has a new checksum and breaks users' pacman cache.
        curl -fsSL --retry 3 -o "$file" "$url/${name//:/.}" && continue
        makepkg -sf --noconfirm
        break
    done
    popd >/dev/null
done

# GitHub turns the ':' of an epoch into '.' in asset names, so the db has to match.
for file in out/*:*; do mv "$file" "${file//:/.}"; done

cd out
repo-add ummitos.db.tar.gz ./*.pkg.tar.zst
mv ummitos.db.tar.gz ummitos.db
mv ummitos.files.tar.gz ummitos.files
