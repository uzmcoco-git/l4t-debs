#!/usr/bin/env bash
set -euo pipefail
[[ $# = 1 && $(uname -m) = aarch64 && $(dpkg --print-architecture) = arm64 ]]
. /etc/os-release
[[ "$ID:$VERSION_CODENAME" = ubuntu:noble ]]
out=$(realpath "$1"); root=$(cd "$(dirname "$0")/.." && pwd)
prefix=/opt/switch-plasma6/qt-6.10.3
wlprefix=/opt/switch-plasma6/wayland-1.26.0
[[ ! -e "$prefix" && -d "$out/payload$prefix" && -d "$wlprefix" ]]
cp -a "$out/payload$prefix" "$prefix"
unset QT_PLUGIN_PATH QML_IMPORT_PATH QML2_IMPORT_PATH QT_QPA_PLATFORM QT_QPA_PLATFORM_PLUGIN_PATH LD_PRELOAD LD_LIBRARY_PATH CMAKE_PREFIX_PATH
export PATH="$prefix/bin:$prefix/libexec:$wlprefix/bin:$PATH"
export PKG_CONFIG_PATH="$wlprefix/lib/pkgconfig"
export CMAKE_PREFIX_PATH="$prefix:$wlprefix"
"$prefix/bin/qtpaths" --qt-version | grep -Fx 6.10.3
"$prefix/bin/qt-cmake" -S "$root/probes" -B "$out/smoke-build" -G Ninja -DCMAKE_PREFIX_PATH="$prefix;$wlprefix" 2>&1 | tee "$out/sdk-configure.log"
cmake --build "$out/smoke-build" --parallel 2 2>&1 | tee "$out/sdk-build.log"
exe="$out/smoke-build/qtbase-wayland-smoke"
readelf -h "$exe" | grep 'AArch64'
ldd "$exe" | tee "$out/sdk-ldd.log"
! grep -F 'not found' "$out/sdk-ldd.log"
grep -E 'libQt6WaylandClient\.so.* /opt/switch-plasma6/qt-6\.10\.3/' "$out/sdk-ldd.log"
grep -E 'libwayland-client\.so.* /opt/switch-plasma6/wayland-1\.26\.0/lib/' "$out/sdk-ldd.log"
ldd "$prefix/lib/libQt6WaylandClient.so.6" | tee "$out/waylandclient-ldd.log"
! grep -F 'not found' "$out/waylandclient-ldd.log"
grep -E 'libwayland-client\.so.* /opt/switch-plasma6/wayland-1\.26\.0/lib/' "$out/waylandclient-ldd.log"
readelf -d "$prefix/lib/libQt6WaylandClient.so.6" | grep -E 'RPATH|RUNPATH' | grep -F "$wlprefix/lib"
# Real X11 connection using the default QPA, without QT_QPA_PLATFORM override.
# Xvfb is software rendering only and not a Switch GPU test.
xvfb-run -a "$exe" xcb 2>&1 | tee "$out/xcb-default-smoke.log"
QT_QPA_PLATFORM=offscreen "$exe" offscreen 2>&1 | tee "$out/offscreen-smoke.log"
grep -Fx 'Qt 6.10.3 QPA xcb; public/private WaylandClient SDK and library load passed' "$out/xcb-default-smoke.log"
grep -Fx 'Qt 6.10.3 QPA offscreen; public/private WaylandClient SDK and library load passed' "$out/offscreen-smoke.log"
# Running probes must not mutate staged actual payload.
(cd "$out/payload"; sha256sum -c "$out/payload.sha256" > "$out/payload-verify.log")
