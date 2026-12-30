#!/usr/bin/env bash
# Native disposable runner only; no system lib replacement.
set -euo pipefail
umask 022
[[ $# = 2 && $(uname -m) = aarch64 && $(dpkg --print-architecture) = arm64 ]]
. /etc/os-release
[[ "$ID:$VERSION_CODENAME" = ubuntu:noble ]]
gcc -dumpfullversion | grep -Eq '^13\.'
getconf GNU_LIBC_VERSION | grep -Fx 'glibc 2.39'
srcroot=$(realpath "$1"); out=$(realpath -m "$2")
test -f "$srcroot/VERIFIED-WAYLAND-SOURCE.json"
[[ ! -e "$out" && ! -e /opt/switch-plasma6 ]]
mkdir "$out"
prefix=/opt/switch-plasma6/wayland-1.26.0
export CC=gcc SOURCE_DATE_EPOCH=1798632000
unset PKG_CONFIG_PATH CMAKE_PREFIX_PATH LD_LIBRARY_PATH LD_PRELOAD
meson setup "$out/build" "$srcroot/wayland-1.26.0" --prefix="$prefix" --libdir=lib --buildtype=release --wrap-mode=nodownload \
  -Dlibraries=true -Dscanner=true -Ddocumentation=false -Dtests=true -Ddtd_validation=true \
  "-Dc_link_args=-Wl,-rpath,$prefix/lib" 2>&1 | tee "$out/configure.log"
meson compile -C "$out/build" -j 2 2>&1 | tee "$out/build.log"
meson test -C "$out/build" --print-errorlogs --timeout-multiplier 2 2>&1 | tee "$out/tests.log"
DESTDIR="$out/payload" meson install -C "$out/build" --no-rebuild 2>&1 | tee "$out/install.log"
test -x "$out/payload$prefix/bin/wayland-scanner"
for f in wayland-client wayland-server wayland-cursor wayland-egl; do
  test -f "$out/payload$prefix/lib/pkgconfig/$f.pc"
  test -e "$out/payload$prefix/lib/lib$f.so"
done
(cd "$out/payload"; find . -type f -print0 | sort -z | xargs -0 sha256sum > "$out/payload.sha256"; sha256sum -c "$out/payload.sha256")
cp "$srcroot/VERIFIED-WAYLAND-SOURCE.json" "$out/"
sudo install -d -m 0755 -o "$(id -u)" -g "$(id -g)" /opt/switch-plasma6
cp -a "$out/payload$prefix" "$prefix"
export PKG_CONFIG_PATH="$prefix/lib/pkgconfig"
for m in wayland-client wayland-server wayland-cursor wayland-egl; do
  test "$(pkg-config --variable=prefix "$m")" = "$prefix"
done
test "$(pkg-config --modversion wayland-client)" = 1.26.0
"$prefix/bin/wayland-scanner" --version 2>&1 | tee "$out/scanner-version.log"
grep -F 1.26.0 "$out/scanner-version.log"
readelf -h "$prefix/lib/libwayland-client.so" | grep 'AArch64'
ldd "$prefix/lib/libwayland-cursor.so" | tee "$out/cursor-ldd.log"
! grep -F 'not found' "$out/cursor-ldd.log"
grep -E 'libwayland-client\.so.* /opt/switch-plasma6/wayland-1\.26\.0/lib/' "$out/cursor-ldd.log"
