#!/bin/bash
# Build every <category>/<name>/PKGBUILD into out/ and index it as the [ummitos] pacman repo.
set -euo pipefail
shopt -s nullglob
cd "$(dirname "$0")"

url=https://github.com/UmmItOS/pacman-repo/releases/latest/download
export PKGDEST=$PWD/out/new
rm -rf out && mkdir -p out/new

# Get the published copy of a file. A published file must keep its bytes, because users
# already have its checksum. So only a 404 means "build it", any other error stops here.
fetch() {
    local status
    status=$(curl -fsSL --retry 3 -o "out/$1" -w '%{http_code}' "$url/$1") && return
    [[ $status == 404 ]] && return 1
    echo "cannot tell whether $1 is published (HTTP $status), try again later" >&2
    exit 1
}

for pkgbuild in */*/PKGBUILD; do
    # GitHub turns the ':' of an epoch into '.' in asset names, so out/ and the db do too.
    names=$(cd "${pkgbuild%/*}" && makepkg --packagelist | sed 's|.*/||; s/:/./g')
    missing=false
    for name in $names; do fetch "$name" || missing=true; done
    $missing || continue

    (cd "${pkgbuild%/*}" && makepkg -sf --noconfirm)
    for file in out/new/*; do
        name=${file##*/} name=${name//:/.}
        # pkgver() can change the name, so ask again. A published file wins over the new build.
        [[ -e out/$name ]] || fetch "$name" || mv "$file" "out/$name"
    done
    rm -f out/new/*
done
rmdir out/new

cd out
repo-add ummitos.db.tar.gz ./*.pkg.tar.zst
mv ummitos.db.tar.gz ummitos.db
mv ummitos.files.tar.gz ummitos.files
