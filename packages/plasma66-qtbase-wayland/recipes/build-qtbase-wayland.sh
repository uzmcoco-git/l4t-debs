#!/usr/bin/env bash
# Candidate recipe: build only Qtbase, in a disposable native Noble ARM64 runner.
# This is not a complete Plasma build and generates no installable production DEB.
set -euo pipefail
umask 022
[ "$#" = 3 ] || { echo "Usage: build-qtbase-wayland.sh VERIFIED_QT_SOURCE_ROOT VERIFIED_WAYLAND_OUTPUT NEW_OUTPUT" >&2; exit 2; }
source_root=$(realpath "$1"); wlout=$(realpath "$2"); out="$3"
[ "$(uname -m)" = aarch64 ] && [ "$(dpkg --print-architecture)" = arm64 ] || { echo "Native ARM64 required" >&2; exit 1; }
[ "$(sed -n 's/^VERSION_CODENAME=//p' /etc/os-release | tr -d '"')" = noble ] || { echo "Noble environment required" >&2; exit 1; }
[ ! -e "$out" ] || { echo "Output exists" >&2; exit 1; }
test -f "$source_root/VERIFIED-SOURCE.json"
src="$source_root/qtbase-everywhere-src-6.10.3"
test -x "$src/configure"
for binary in cmake ninja gcc g++ readelf python3; do command -v "$binary" >/dev/null;done
# Keep compiler and host runtime compatible with Ubuntu 24.04.
gcc -dumpfullversion | grep -Eq '^13\.'
getconf GNU_LIBC_VERSION | grep -Fx 'glibc 2.39'
mkdir -p "$out"
out=$(realpath "$out")
mkdir "$out/build" "$out/payload"
wlprefix=/opt/switch-plasma6/wayland-1.26.0
test -f "$wlout/VERIFIED-WAYLAND-SOURCE.json"
test -d "$wlout/payload$wlprefix" && test -d "$wlprefix"
(cd "$wlout/payload"; sha256sum -c "$wlout/payload.sha256")
cp -a "$wlout/payload/." "$out/payload/"
avail=$(df -Pk "$out" | awk 'END{print $4}')
[ "$avail" -ge 8388608 ] || { echo "Need >=8GiB free for this stage" >&2; exit 1; }
prefix=/opt/switch-plasma6/qt-6.10.3
unset QT_PLUGIN_PATH QML2_IMPORT_PATH QML_IMPORT_PATH QT_QPA_PLATFORM LD_LIBRARY_PATH CMAKE_PREFIX_PATH
export CC=gcc CXX=g++
export PATH="$wlprefix/bin:$PATH"
export PKG_CONFIG_PATH="$wlprefix/lib/pkgconfig"
export CMAKE_PREFIX_PATH="$wlprefix"
for m in wayland-client wayland-server wayland-cursor wayland-egl; do
  test "$(pkg-config --variable=prefix "$m")" = "$wlprefix"
done
[ "$(pkg-config --modversion wayland-client)" = 1.26.0 ]
[ "$(command -v wayland-scanner)" = "$wlprefix/bin/wayland-scanner" ]
export SOURCE_DATE_EPOCH=1798632000
cd "$out/build"
# These options were checked in exact authenticated Qtbase 6.10.3 config_help
# and src/gui/configure.cmake. Explicit feature gates must not silently disable.
"$src/configure" -prefix "$prefix" -release -opensource -confirm-license -shared \
  -nomake examples -nomake tests -no-pch -xcb -xcb-xlib -default-qpa xcb \
  -opengl desktop -feature-xcb-glx-plugin -feature-xcb-egl-plugin -feature-egl \
  -feature-wayland -feature-waylandscanner -feature-wayland-client -feature-wayland-egl -R "$wlprefix/lib" \
  2>&1 | tee "$out/configure.log"
# Exact Qt bundled ECM FindWayland/Scanner cache variable names verified.
for c in Client Server Cursor Egl; do
  grep -E "^Wayland_${c}_LIBRARY:FILEPATH=" CMakeCache.txt | grep -F "=$wlprefix/lib/"
  grep -E "^Wayland_${c}_INCLUDE_DIR:PATH=" CMakeCache.txt | grep -F "=$wlprefix/include"
done
grep -E '^WaylandScanner_EXECUTABLE:FILEPATH=' CMakeCache.txt | grep -Fx "WaylandScanner_EXECUTABLE:FILEPATH=$wlprefix/bin/wayland-scanner"
for feat in wayland waylandscanner wayland_client wayland_egl; do
  grep -E "^QT_FEATURE_${feat}:[A-Z]+=(ON|TRUE|1)$" CMakeCache.txt
done | tee "$out/wayland-feature-cache.log"
# Save selected toolchain evidence; the runtime ldd/SDK smoke is separate.
grep -E '^(Wayland_|WaylandScanner_|QT_EXTRA_RPATHS)' CMakeCache.txt > "$out/wayland-cache.log"
cmake --build . --parallel 2 2>&1 | tee "$out/build.log"
DESTDIR="$out/payload" cmake --install . 2>&1 | tee "$out/install.log"
test -f "$out/payload$prefix/lib/cmake/Qt6/Qt6Config.cmake"
find "$out/payload$prefix" -type f -name libqxcb.so | grep .
find "$out/payload$prefix" -type f -name libqxcb-glx-integration.so | grep .
find "$out/payload$prefix" -type f -name libqxcb-egl-integration.so | grep .
test -f "$out/payload$prefix/lib/cmake/Qt6WaylandClient/Qt6WaylandClientConfig.cmake"
test -f "$out/payload$prefix/lib/cmake/Qt6WaylandClientPrivate/Qt6WaylandClientPrivateConfig.cmake"
test -f "$out/payload$prefix/lib/libQt6WaylandClient.so.6.10.3"
test -x "$out/payload$prefix/libexec/qtwaylandscanner"
test -f "$out/payload$prefix/plugins/platforms/libqwayland.so"
cp "$source_root/VERIFIED-SOURCE.json" "$wlout/VERIFIED-WAYLAND-SOURCE.json" "$out/"
python3 - "$out" <<'PY'
import hashlib,pathlib,re,subprocess,sys
root=pathlib.Path(sys.argv[1]); payload=root/"payload"
elf_count=0
with (root/"payload.sha256").open("w") as f:
 for p in sorted(payload.rglob("*")):
  if p.is_symlink() or not p.is_file():continue
  with p.open("rb") as inp:
   head=inp.read(4);inp.seek(0);h=hashlib.file_digest(inp,"sha256").hexdigest()
  f.write(f"{h}  {p.relative_to(payload)}\n")
  if head!=b"\x7fELF":continue
  info=subprocess.check_output(["readelf","-h",p],text=True)
  if "AArch64" not in info:raise SystemExit("Non-AArch64 ELF: "+str(p))
  versions=subprocess.run(["readelf","--version-info",p],capture_output=True,text=True,check=True).stdout
  for x in re.findall(r"GLIBC_(\d+)\.(\d+)",versions):
   if tuple(map(int,x))>(2,39):raise SystemExit("GLIBC too new: "+str(p))
  elf_count+=1
assert elf_count>0,elf_count
print("Verified ARM64 ELF files",elf_count)
PY
# Deliberately no DEB assembly or installation. Runtime dependencies and
# licensing/source correspondence must be reviewed before a future package gate.
echo "Qtbase with WaylandClient and XCB staged, not published; no Switch GPU claim."

