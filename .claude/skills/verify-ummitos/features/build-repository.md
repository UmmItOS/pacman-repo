# Build the repository

A maintainer runs `./build.sh` and gets every package plus the database in `out/`. CI runs the same script.

## Sub-features

- `build-empty` works with no packages.
- `build-package` builds a package and lists it in the database.
- `build-epoch` replaces the `:` of an epoch with `.` in the file name, as GitHub does.
- `build-reuse` downloads a version that is already published instead of building it.
- `build-bump` builds again after a `pkgrel` bump.
- `build-stop` stops when it cannot tell whether a version is published.

## How to get to it (user POV)

- Run `./build.sh` in the repository root.
- Push to `main`. See [Publish a release](./publish-release.md).

## Driving it with verify.sh

Preconditions: `$V doctor` exits 0.

- **Repository as it is.** `$V build "$R"`. Ends with `build.sh exit=0` and lists `ummitos.db` and `ummitos.files`.
- **Package and epoch.** `$V build "$R" fixture`. Lists `verify-fixture-1.1.0-1-any.pkg.tar.zst`: epoch `1`, version `1.0`.
- **Reuse, bump, stop.** Serve that build as if it were published. The second build reuses it and prints `reused`. After a bump it builds `verify-fixture-1.1.0-2-any.pkg.tar.zst`. With the server gone it ends with `exit=1` and `cannot tell whether ... is published`:

  ```bash
  W=$R/work/repo; P=$R/work/published; port=$((20000 + RANDOM % 20000))
  cp -R "$W/out" "$P"
  python3 -I -m http.server $port --bind 127.0.0.1 --directory "$P" >/dev/null 2>&1 & server=$!; sleep 1
  sed -i "s|^url=.*|url=http://127.0.0.1:$port|" "$W/build.sh"
  "$W/build.sh" > "$R/evidence/reuse.txt" 2>&1; echo "exit=$?"
  cmp "$P"/*.zst "$W"/out/*.zst && ! grep 'Making package' "$R/evidence/reuse.txt" && echo reused
  sed -i 's/^pkgrel=1$/pkgrel=2/' "$W/pen-packages/verify-fixture/PKGBUILD"
  "$W/build.sh" > "$R/evidence/bump.txt" 2>&1; echo "exit=$?"
  ls "$W/out" | tee -a "$R/evidence/bump.txt"
  kill $server
  "$W/build.sh" > "$R/evidence/stop.txt" 2>&1; echo "exit=$?"; tail -n 1 "$R/evidence/stop.txt"
  ```

## Gotchas

- `$V build` makes a fresh copy, which undoes the `sed` edits. Call `$W/build.sh` directly after them.
- A `curl: (22) ... 404` line is normal. It means the version is not published, so it gets built.
- The host's `makepkg.conf` may turn on `debug`, which adds a `-debug` package. CI turns that off.
- The host build uses installed libraries and may ask for `sudo` to install missing dependencies. CI starts from a clean container.
