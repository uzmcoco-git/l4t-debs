#!/usr/bin/env bash
# Native Ubuntu Noble ARM64 CI only. No deployment or package publishing.
set -euo pipefail
umask 022
[[ $(uname -m) == aarch64 && $(dpkg --print-architecture) == arm64 ]]
. /etc/os-release
[[ "$ID:$VERSION_CODENAME" == ubuntu:noble ]]
gcc-14 -dumpfullversion | grep -E '^14\.'
g++-14 -dumpfullversion | grep -E '^14\.'
getconf GNU_LIBC_VERSION | grep -Fx 'glibc 2.39'
base=$(realpath "$1");source=$(realpath "$2");out=$(realpath -m "$3")
[[ ! -e "$out" ]];mkdir "$out"
# Native Noble GCC 14 provides C++23 range-to-container conversion used by
# libkscreen. Noble ARM64 already ships the GCC 14 libstdc++ ABI.
# https://gcc.gnu.org/gcc-14/changes.html
# https://packages.ubuntu.com/en/noble/arm64/libstdc%2B%2B6
dpkg-query -W gcc-14 g++-14 libstdc++6 libgcc-s1 | tee "$out/native-toolchain.log"
apt-cache policy gcc-14 g++-14 libstdc++6 | tee -a "$out/native-toolchain.log"
cat > "$out/ranges-probe.cpp" <<'CPP'
#include <ranges>
#include <vector>
int main(){
 auto x=std::views::iota(0,4) | std::ranges::to<std::vector>();
 return x.size()!=4 || x[3]!=3;
}
CPP
g++-14 -std=c++23 "$out/ranges-probe.cpp" -o "$out/ranges-probe"
"$out/ranges-probe"
readelf --version-info /usr/lib/aarch64-linux-gnu/libstdc++.so.6 > "$out/noble-libstdcxx-versions.log"
prefix=/opt/switch-plasma6
qt=$prefix/qt-6.10.3;wl=$prefix/wayland-1.26.0;kf=$prefix/kf6-6.24.1;plasma=$prefix/plasma-6.6.7;helpers=$prefix/plasma-helpers-6.6.7;extras=$prefix/plasma-extras-6.6.7
test ! -e "$prefix"
sudo install -d -m 0755 -o "$(id -u)" -g "$(id -g)" "$prefix"
cp -a "$base$qt" "$qt";cp -a "$base$wl" "$wl";cp -a "$base$kf" "$kf";cp -a "$base$plasma" "$plasma";cp -a "$base$helpers" "$helpers";cp -a "$base$extras" "$extras"
unset QT_PLUGIN_PATH QML2_IMPORT_PATH QML_IMPORT_PATH QT_QPA_PLATFORM LD_LIBRARY_PATH CMAKE_PREFIX_PATH LD_PRELOAD
export PATH="$extras/bin:$plasma/bin:$helpers/bin:$kf/bin:$qt/bin:$qt/libexec:$wl/bin:$PATH"
export PKG_CONFIG_PATH="$extras/share/pkgconfig:$extras/lib/pkgconfig:$helpers/share/pkgconfig:$helpers/lib/pkgconfig:$plasma/share/pkgconfig:$plasma/lib/pkgconfig:$kf/share/pkgconfig:$kf/lib/pkgconfig:$qt/lib/pkgconfig:$wl/lib/pkgconfig"
export CMAKE_PREFIX_PATH="$extras:$plasma:$helpers:$kf:$qt:$wl" CC=gcc-14 CXX=g++-14 SOURCE_DATE_EPOCH=1798632000
"$qt/bin/qtpaths" --qt-version | grep -Fx 6.10.3
pkg-config --modversion wayland-client | grep -Fx 1.26.0
for mod in Qt6Core Qt6Gui Qt6DBus Qt6Widgets Qt6WaylandClient Qt6Positioning;do
 pkg-config --modversion "$mod" | grep -Fx 6.10.3
 pkg-config --variable=pcfiledir "$mod" | grep -Fx "$qt/lib/pkgconfig"
done
export QT_PLUGIN_PATH="$plasma/lib/qt6/plugins:$extras/lib/qt6/plugins:$helpers/lib/qt6/plugins:$kf/lib/qt6/plugins:$qt/plugins" QML2_IMPORT_PATH="$plasma/lib/qt6/qml:$extras/lib/qt6/qml:$helpers/lib/qt6/qml:$kf/lib/qt6/qml:$qt/qml" QML_IMPORT_PATH="$plasma/lib/qt6/qml:$extras/lib/qt6/qml:$helpers/lib/qt6/qml:$kf/lib/qt6/qml:$qt/qml" XDG_DATA_DIRS="$plasma/share:$extras/share:$helpers/share:$kf/share:/usr/share"
previous=$prefix/plasma-device-6.6.7;support=$prefix/gear-support-qt6
cp -a "$base$previous" "$previous";cp -a "$base$support" "$support"
device=$prefix/plasma-discover-6.6.7;mkdir "$device"
export PATH="$device/bin:$previous/bin:$support/bin:$PATH" PKG_CONFIG_PATH="$device/lib/pkgconfig:$device/share/pkgconfig:$previous/lib/pkgconfig:$support/lib/pkgconfig:$PKG_CONFIG_PATH" CMAKE_PREFIX_PATH="$device:$previous:$support:$CMAKE_PREFIX_PATH"
export QT_PLUGIN_PATH="$device/lib/qt6/plugins:$previous/lib/qt6/plugins:$support/lib/qt6/plugins:$QT_PLUGIN_PATH" QML2_IMPORT_PATH="$device/lib/qt6/qml:$previous/lib/qt6/qml:$support/lib/qt6/qml:$QML2_IMPORT_PATH" QML_IMPORT_PATH="$device/lib/qt6/qml:$previous/lib/qt6/qml:$support/lib/qt6/qml:$QML_IMPORT_PATH" XDG_DATA_DIRS="$device/share:$previous/share:$support/share:$XDG_DATA_DIRS"
mkdir -m700 "$out/smoke-home" "$out/smoke-runtime"
# Noble core already has independently compiled AppStreamQt 1.0.6 and
# PackageKitQt6 1.1.4 (ABI 2), so select those exact private CMake exports.
# Gear support also has PackageKitQt6 1.1.1 (ABI 1), do not use that older SDK here.
grep -F 'PACKAGE_VERSION "1.0.6"' "$kf/lib/cmake/AppStreamQt/AppStreamQtConfigVersion.cmake"
test -f "$kf/lib/cmake/packagekitqt6/packagekitqt6-config.cmake"
# ECMFindQmlModule 6.24.1 searches find_file(qmldir) in CMAKE_INCLUDE_PATH
# as well as the install destination. The actual required module already
# exists in the accepted private KF6 SDK; do not copy or fabricate qmldir.
kitemmodels_qml="$kf/lib/qt6/qml/org/kde/kitemmodels"
test -f "$kitemmodels_qml/qmldir"
grep -Fx "module org.kde.kitemmodels" "$kitemmodels_qml/qmldir"
cat > "$out/discover-scope.json" <<'JSON'
{"required":"Ubuntu PackageKit/APT, Flatpak, fwupd, KDE NewStuff (KNS); native Qt6 AppStream 1.0.6, PackageKitQt6 1.1.4","optional":"Snap Qt6 >=1.65 not available in Noble native dependency set; APK, rpm-ostree, SteamOS and sysupdate not Ubuntu L4T; optional QtWebView awaits coherent Qt SDK","test":"read-only backend list and native Discover UI in isolated Noble ARM64 guest; no package install or update transaction in Discover"}
JSON
# Upstream installs libDiscoverCommon.so under lib/plasma-discover, but
# the backend plugins omit this private directory from their RUNPATH.
# Add it only to the four actual retained backend targets, preserving all
# existing paths and native ABI verification. Preserve actual source diff.
original="$out/discover-CMakeLists.original"
cp "$source/discover-6.6.7/CMakeLists.txt" "$original"
cat >> "$source/discover-6.6.7/CMakeLists.txt" <<'CMAKEPATCH'

# Private isolated Switch L4T install: runtime loading without global ldconfig.
foreach(backend kns-backend packagekit-backend flatpak-backend fwupd-backend)
    if(NOT TARGET ${backend})
        message(FATAL_ERROR "Required Discover backend target missing: ${backend}")
    endif()
    set_property(TARGET ${backend} APPEND PROPERTY INSTALL_RPATH "${CMAKE_INSTALL_FULL_LIBDIR}/plasma-discover")
endforeach()
CMAKEPATCH
diff -u --label a/CMakeLists.txt --label b/CMakeLists.txt "$original" "$source/discover-6.6.7/CMakeLists.txt" > "$out/discover-private-rpath.patch" || [[ $? == 1 ]]
for m in discover;do
 b="$out/build-$m";d="$out/stage-$m";mkdir "$d"
 cmake -S "$source/$m-6.6.7" -B "$b" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$device" \
  -DCMAKE_PREFIX_PATH="$device;$previous;$plasma;$extras;$helpers;$kf;$qt;$wl;$support" -DCMAKE_INSTALL_RPATH="$device/lib;$previous/lib;$plasma/lib;$extras/lib;$helpers/lib;$kf/lib;$qt/lib;$wl/lib;$support/lib" -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF -DCMAKE_INSTALL_LIBDIR=lib \
  -DQT_MAJOR_VERSION=6 -DBUILD_TESTING=OFF -DBUILD_QCH=OFF -DKDE_INSTALL_USE_QT_SYS_PATHS=OFF -DKDE_INSTALL_LIBDIR=lib -DKDE_INSTALL_QTPLUGINDIR=lib/qt6/plugins -DKDE_INSTALL_QMLDIR=lib/qt6/qml \
  -DKDE_INSTALL_SYSCONFDIR=etc -DKDE_INSTALL_AUTOSTARTDIR=etc/xdg/autostart -DKDE_INSTALL_DBUSDIR=share/dbus-1 -DKDE_INSTALL_DBUSSYSTEMSERVICEDIR=share/dbus-1/system-services -DKDE_INSTALL_SYSTEMDUSERUNITDIR=lib/systemd/user -DKDE_INSTALL_DBUSSERVICEDIR=share/dbus-1/services \
  -DCMAKE_INCLUDE_PATH="$kitemmodels_qml" -Dpackagekitqt6_DIR="$kf/lib/cmake/packagekitqt6" -DAppStreamQt_DIR="$kf/lib/cmake/AppStreamQt" -DKF6KirigamiAddons_DIR="$helpers/lib/cmake/KF6KirigamiAddons" \
  -DBUILD_PackageKitBackend=ON -DBUILD_FlatpakBackend=ON -DBUILD_FwupdBackend=ON -DWITH_KCM=ON -DWITH_NOTIFIER=ON \
  -DBUILD_SnapBackend=OFF -DBUILD_AlpineApkBackend=OFF -DBUILD_RpmOstreeBackend=OFF -DBUILD_SteamOSBackend=OFF -DBUILD_SystemdSysupdateBackend=OFF -DBUILD_DummyBackend=OFF 2>&1 | tee "$out/$m-configure.log"
 grep -E "Qt6(Core)?_DIR:PATH=/opt/switch-plasma6/qt-6.10.3/" "$b/CMakeCache.txt"
 grep -F "$kf/lib/cmake/packagekitqt6" "$b/CMakeCache.txt";grep -F "$kf/lib/cmake/AppStreamQt" "$b/CMakeCache.txt";grep -F "$helpers/lib/cmake/KF6KirigamiAddons" "$b/CMakeCache.txt"
 ! grep -E "Qt5(Core|Gui|Widgets)?_DIR:PATH=/" "$b/CMakeCache.txt"
 cmake --build "$b" --parallel 3 2>&1 | tee "$out/$m-build.log"
 DESTDIR="$d" cmake --install "$b" 2>&1 | tee "$out/$m-install.log"
 # Relocate only absolute symlinks whose targets are already within our
 # private Gear prefix; keep the same target, ensure safe portable tar.
 python3 - "$d" "$device" "$m" "$out" <<'PYINSTALL'
import hashlib,pathlib,sys,os,json
stage,device=map(pathlib.Path,sys.argv[1:3]);m=sys.argv[3];out=pathlib.Path(sys.argv[4]);src=stage/device.relative_to('/')
assert src.is_dir()
files={};links={};converted={}
for p in stage.rglob('*'):
 if p.is_file() or p.is_symlink():assert src in p.parents,p
for p in src.rglob('*'):
 q=device/p.relative_to(src)
 if p.is_symlink():
  target=p.readlink()
  if target.is_absolute():
   assert target.is_relative_to(device),(p,target)
   new=os.path.relpath(target,q.parent);p.unlink();p.symlink_to(new);converted[str(q)]=str(target)
  links[str(q)]=str(p.readlink())
 elif p.is_file():files[str(q)]=hashlib.sha256(p.read_bytes()).hexdigest()
 if not q.exists() and not q.is_symlink():continue
 if p.is_symlink():assert q.is_symlink() and p.readlink()==q.readlink(),q
 elif p.is_dir():assert q.is_dir() and not q.is_symlink(),q
 elif p.is_file():assert q.is_file() and not q.is_symlink() and hashlib.sha256(p.read_bytes()).digest()==hashlib.sha256(q.read_bytes()).digest(),q
 else:raise ValueError(p)
(out/(m+'-ownership.json')).write_text(json.dumps({'files':files,'links':links,'relocated_absolute_links':converted},indent=2)+'\n')
PYINSTALL
 cp -a "$d$device/." "$device/"
 rm -rf "$b" "$d"
done
set -x
test -x "$device/bin/plasma-discover"
for backend in packagekit flatpak fwupd kns;do
 test -f "$device/lib/qt6/plugins/discover/$backend-backend.so"
done
set +x
cat > "$out/discover-smoke.sh" <<'SMOKE'
#!/usr/bin/env bash
set -euo pipefail
device=$1;out=$2
"$device/bin/plasma-discover" --version |tee "$out/discover-version.log";grep -F '6.6.7' "$out/discover-version.log"
"$device/bin/plasma-discover" --listbackends 2>&1 |tee "$out/discover-backends.log"
for backend in packagekit flatpak fwupd kns;do grep -i -F "$backend" "$out/discover-backends.log";done
# Start only the requested Ubuntu package backend in a disposable guest, never
# a Discover update/install operation.
"$device/bin/plasma-discover" --backends packagekit-backend > "$out/discover-runtime.log" 2>&1 & app=$!
trap 'kill "$app" 2>/dev/null || :;wait "$app" 2>/dev/null || :' EXIT
# Qt may use org.kde.discover or discover rather than the executable name
# in WM_CLASS. Verify a real, mapped application window owned by this PID.
: > "$out/discover-window.log"
for i in $(seq 1 120);do
 kill -0 "$app"
 while read -r wid;do
  [[ -n "$wid" ]] || continue
  props=$(xprop -id "$wid" WM_CLASS _NET_WM_NAME _NET_WM_PID 2>/dev/null || :)
  geom=$(xwininfo -id "$wid" 2>/dev/null || :)
  if grep -iq 'discover' <<<"$props" && grep -Eq "_NET_WM_PID.*= $app$" <<<"$props" &&
     grep -q 'Map State: IsViewable' <<<"$geom" &&
     awk '/Width:/{w=$2}/Height:/{h=$2}END{exit !(w>=320 && h>=240)}' <<<"$geom";then
   printf '%s\n%s\n%s\n' "$wid" "$props" "$geom" > "$out/discover-window.log"
   break
  fi
 done < <(xdotool search --onlyvisible --pid "$app" 2>/dev/null || :)
 [[ ! -s "$out/discover-window.log" ]] || break
 sleep .3
done
if [[ ! -s "$out/discover-window.log" ]];then
 xwininfo -root -tree > "$out/discover-window-tree.log" || :
 cat "$out/discover-runtime.log" >&2
 exit 1
fi
cat "$out/discover-window.log";kill -0 "$app"
echo 'Native Discover Ubuntu PackageKit backend and real visible window; compiled Flatpak, fwupd, KNS also listed' |tee "$out/runtime-smoke.log"
SMOKE
HOME="$out/smoke-home" XDG_CONFIG_HOME="$out/smoke-home/.config" XDG_CACHE_HOME="$out/smoke-home/.cache" XDG_RUNTIME_DIR="$out/smoke-runtime" XDG_CONFIG_DIRS="$device/etc/xdg:$previous/etc/xdg:$plasma/etc/xdg:$kf/etc/xdg:/etc/xdg" XDG_MENU_PREFIX=plasma- XDG_CURRENT_DESKTOP=KDE XDG_SESSION_TYPE=x11 xvfb-run -a -s '-screen 0 1280x720x24 +extension GLX +extension RANDR +extension COMPOSITE' env QT_QPA_PLATFORM=xcb LIBGL_ALWAYS_SOFTWARE=1 dbus-run-session -- bash "$out/discover-smoke.sh" "$device" "$out"
python3 - "$base" "$prefix" "$out" <<'PYVERIFY'
import pathlib,sys,hashlib,re,subprocess,json,collections
base,prefix,out=map(pathlib.Path,sys.argv[1:]);base=base/prefix.relative_to('/')
def digest(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
gear=prefix/'plasma-discover-6.6.7';pfx=str(prefix)
oldfiles={p.relative_to(base).as_posix():digest(p) for p in base.rglob('*') if p.is_file() and not p.is_symlink()}
oldlinks={p.relative_to(base).as_posix():str(p.readlink()) for p in base.rglob('*') if p.is_symlink()}
afterfiles={p.relative_to(prefix).as_posix():digest(p) for p in prefix.rglob('*') if p.is_file() and not p.is_symlink() and gear not in p.parents}
afterlinks={p.relative_to(prefix).as_posix():str(p.readlink()) for p in prefix.rglob('*') if p.is_symlink() and gear not in p.parents}
assert len(oldfiles)==57701 and len(oldlinks)==24959 and oldfiles==afterfiles and oldlinks==afterlinks
abi_pattern=r'(?:GLIBCXX|CXXABI)_[A-Za-z0-9_.]+'
stdabi=set(re.findall(abi_pattern,(out/'noble-libstdcxx-versions.log').read_text()))
elf=0;actualfiles={};actuallinks={}
with (out/'payload.sha256').open('w') as f,(out/'new-elf-ldd.log').open('w') as l:
 for p in sorted(gear.rglob('*')):
  if p.is_symlink():
   assert not p.readlink().is_absolute() and p.resolve().is_relative_to(gear),p
   actuallinks[str(p)]=str(p.readlink());continue
  if not p.is_file():continue
  h=digest(p);actualfiles[str(p)]=h;f.write(f'{h}  {p.relative_to("/")}\n')
  with p.open('rb') as q:
   if q.read(4)!=b'\x7fELF':continue
  elf+=1
  assert 'AArch64' in subprocess.check_output(['readelf','-h',p],text=True),p
  v=subprocess.check_output(['readelf','--version-info',p],text=True)
  assert all(tuple(map(int,x))<=(2,39) for x in re.findall(r'GLIBC_(\d+)\.(\d+)',v)) and set(re.findall(abi_pattern,v))<=stdabi,p
  dynamic=subprocess.check_output(['readelf','-d',p],text=True)
  if '(NEEDED)' not in dynamic:continue
  r=subprocess.check_output(['ldd',p],text=True);l.write(str(p)+'\n'+r+'\n');assert 'not found' not in r and 'libQt5' not in r,p
  for lib,where in re.findall(r'(libAppStreamQt\S+|libappstream\.so\S*|libpackagekitqt6\S+)\s+=>\s+(\S+)',r):
   assert where.startswith(pfx+'/kf6-6.24.1/lib/'),(p,lib,where)
  for name,link in re.findall(r'(libQt6\S+|libKF6\S+|libKExiv2Qt6\S+|libPlasmaActivities\S+|libkonsole\S+|libkate\S+|libkerfuffle\S+|libpowerdevil\S+|libplasmanm\S+|libplasma-volume\S+|libQCoro6\S+|libKScreen\S+|libPlasma\S+|libLayerShellQt\S+)\s+=>\s+(\S+)',r):
   if name.startswith('libQt6'):expect=[pfx+'/qt-6.10.3/lib/']
   elif name.startswith(('libKF6BalooWidgets','libKF6KExiv2','libKExiv2Qt6','libkonsole','libkate','libkerfuffle')):expect=[pfx+'/plasma-discover-6.6.7/lib/']
   elif name.startswith(('libpowerdevil','libplasmanm','libplasma-volume')):expect=[pfx+'/plasma-discover-6.6.7/lib/']
   elif name.startswith(('libPlasma','libKScreen','libKF6Screen','libLayerShellQt')):expect=[pfx+'/plasma-6.6.7/lib/']
   elif name.startswith('libQCoro6'):expect=[pfx+'/plasma-extras-6.6.7/lib/']
   elif name.startswith('libKF6PulseAudioQt'):expect=[pfx+'/plasma-helpers-6.6.7/lib/']
   else:expect=[pfx+'/kf6-6.24.1/lib/']
   assert any(link.startswith(x) for x in expect),(p,name,link)
expectedfiles={};expectedlinks={}
for file in sorted(out.glob('*-ownership.json')):
 j=json.loads(file.read_text())
 for p,h in j['files'].items():
  assert p not in expectedfiles or expectedfiles[p]==h,p;expectedfiles[p]=h
 for p,x in j['links'].items():
  assert p not in expectedlinks or expectedlinks[p]==x,p;expectedlinks[p]=x
assert expectedfiles==actualfiles and expectedlinks==actuallinks
assert elf>=5
(out/'base-receipt.log').write_text(f'Exact accepted Desktop, Device integration and Gear support inputs; unchanged {len(oldfiles)} files, {len(oldlinks)} links. Discover {len(actualfiles)} files, {len(actuallinks)} links, {elf} native ELF; separate per-source ownership manifests.\n')
print('Discover files, links, ELF:',len(actualfiles),len(actuallinks),elf)
PYVERIFY
tar -C / -czf "$out/plasma-discover-payload.tar.gz" opt/switch-plasma6/plasma-discover-6.6.7
cp "$source/VERIFIED-PLASMA-DISCOVER-SOURCES.json" "$out/"
cp -a "$source/corresponding-source" "$out/"
cp "$out/discover-private-rpath.patch" "$out/corresponding-source/"
cp "$source"/*-signature.log "$out/"
