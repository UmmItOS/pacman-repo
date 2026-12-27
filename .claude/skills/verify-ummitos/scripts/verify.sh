#!/bin/bash
# Drives the [ummitos] pacman repo the way a user does. Usage is in ../SKILL.md.
set -euo pipefail
repo=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
image=archlinux:latest
published=https://github.com/UmmItOS/pacman-repo/releases/latest/download

need_run() { [[ ${1:-} == /tmp/verify-ummitos.* && -d $1/evidence ]] || { echo "not a run directory: '${1:-}'. Create one with: verify.sh start" >&2; exit 1; }; }

case ${1:-} in
start)
    run=$(mktemp -d /tmp/verify-ummitos.XXXXXX)
    mkdir "$run/evidence" "$run/work"
    echo "$run"
    ;;
doctor)
    bad=0
    check() { if "${@:2}" >/dev/null 2>&1; then echo "ok   $1"; else echo "FAIL $1"; bad=1; fi; }
    check "makepkg and repo-add on PATH" type makepkg repo-add
    check "docker daemon reachable" docker info
    check "image $image present (else: docker pull $image)" docker image inspect "$image"
    check "build.sh parses" bash -n "$repo/build.sh"
    check "README has an [ummitos] snippet" grep -qx '\[ummitos\]' "$repo/README.md"
    check "published ummitos.db downloads" curl -fsSL -o /dev/null "$published/ummitos.db"
    check "published ummitos.files downloads" curl -fsSL -o /dev/null "$published/ummitos.files"
    exit $bad
    ;;
build) # <run> [fixture]
    need_run "${2:-}"; run=$2; work=$run/work/repo
    rm -rf "$work"
    cp -R "$repo" "$work"
    git -C "$work" clean -fdXq
    if [[ ${3:-} == fixture ]]; then
        mkdir -p "$work/pen-packages/verify-fixture"
        cat > "$work/pen-packages/verify-fixture/PKGBUILD" <<'PKG'
pkgname=verify-fixture
pkgver=1.0
pkgrel=1
epoch=1
pkgdesc="Verification scaffolding, never published"
arch=('any')
license=('GPL-3.0-or-later')
options=(!debug)
package() {
    install -d "$pkgdir/usr/bin"
    printf '#!/bin/sh\necho fixture ok\n' > "$pkgdir/usr/bin/verify-fixture"
    chmod 755 "$pkgdir/usr/bin/verify-fixture"
}
PKG
    fi
    { "$work/build.sh"; echo "build.sh exit=0"; ls -l "$work/out"; } 2>&1 | tee "$run/evidence/build-${3:-as-is}.txt"
    ;;
pacman) # <run> <local|published> <label> '<commands>'
    need_run "${2:-}"; run=$2 source=$3 label=$4 commands=$5
    conf=$(sed -n '/^```ini$/,/^```$/{/^```/d;p}' "$repo/README.md")
    mount=()
    case $source in
    local) conf=$(sed 's|^Server = .*|Server = file:///repo|' <<<"$conf"); mount=(-v "$run/work/repo/out:/repo:ro") ;;
    published) ;;
    *) echo "source must be local or published" >&2; exit 1 ;;
    esac
    code=0
    docker run --rm --label "verify-ummitos=${run##*/}" "${mount[@]}" -e CONF="$conf" "$image" \
        bash -c 'printf "\n%s\n" "$CONF" >> /etc/pacman.conf; tail -n 3 /etc/pacman.conf; set -ex; '"$commands" \
        2>&1 | tee "$run/evidence/$label.txt" || code=$?
    echo "exit=$code" | tee -a "$run/evidence/$label.txt"
    exit "$code"
    ;;
cleanup) # <run>
    need_run "${2:-}"
    docker ps -aq --filter "label=verify-ummitos=${2##*/}" | xargs -r docker rm -f >/dev/null
    rm -rf "$2/work"
    echo "evidence kept in $2/evidence:"; ls "$2/evidence"
    ;;
*)
    echo "usage: verify.sh start | doctor | build <run> [fixture] | pacman <run> <local|published> <label> '<commands>' | cleanup <run>" >&2
    exit 1
    ;;
esac
