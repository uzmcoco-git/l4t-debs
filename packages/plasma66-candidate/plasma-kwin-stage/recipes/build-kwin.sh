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
for m in aurorae kwin-x11;do
 b="$out/build-$m";d="$out/stage-$m";mkdir "$d"
 extra=()
 if [[ "$m" == kwin-x11 ]];then
  extra=(-DKWIN_BUILD_X11=ON -DKWIN_BUILD_X11_BACKEND=ON -DKWIN_BUILD_DECORATIONS=ON -DKWIN_BUILD_KCMS=ON -DKWIN_BUILD_NOTIFICATIONS=ON -DKWIN_BUILD_SCREENLOCKER=ON -DKWIN_BUILD_TABBOX=ON -DKWIN_BUILD_GLOBALSHORTCUTS=ON -DKWIN_BUILD_RUNNERS=ON -DKWIN_BUILD_ACTIVITIES=ON)
 fi
 cmake -S "$source/$m-6.6.7" -B "$b" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$plasma" \
  -DCMAKE_PREFIX_PATH="$plasma;$extras;$helpers;$kf;$qt;$wl" -DCMAKE_INSTALL_RPATH="$plasma/lib;$extras/lib;$helpers/lib;$kf/lib;$qt/lib;$wl/lib" \
  -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF -DCMAKE_INSTALL_LIBDIR=lib \
  -DQT_MAJOR_VERSION=6 -DBUILD_TESTING=OFF -DBUILD_QCH=OFF -DKDE_INSTALL_USE_QT_SYS_PATHS=OFF \
  -DKDE_INSTALL_LIBDIR=lib -DKDE_INSTALL_QTPLUGINDIR=lib/qt6/plugins -DKDE_INSTALL_QMLDIR=lib/qt6/qml \
  -DKDE_INSTALL_SYSCONFDIR=etc -DKDE_INSTALL_AUTOSTARTDIR=etc/xdg/autostart -DKDE_INSTALL_DBUSDIR=share/dbus-1 -DKDE_INSTALL_DBUSSYSTEMSERVICEDIR=share/dbus-1/system-services -DKDE_INSTALL_SYSTEMDUSERUNITDIR=lib/systemd/user -DKDE_INSTALL_DBUSSERVICEDIR=share/dbus-1/services \
  "${extra[@]}" 2>&1 | tee "$out/$m-configure.log"
 if [[ "$m" == kwin-x11 ]];then
  grep -Fx "KWIN_BUILD_X11_BACKEND:BOOL=ON" "$b/CMakeCache.txt"
  grep -Fx "KWIN_BUILD_SCREENLOCKER:BOOL=ON" "$b/CMakeCache.txt"
  grep -Fx "KWIN_BUILD_GLOBALSHORTCUTS:BOOL=ON" "$b/CMakeCache.txt"
  grep -E "QAccessibilityClient6_DIR:PATH=/opt/switch-plasma6/plasma-extras-6.6.7/" "$b/CMakeCache.txt"
  cp "$b/CMakeCache.txt" "$out/kwin-x11-cmake-cache.log"
 fi
 cmake --build "$b" --parallel 3 2>&1 | tee "$out/$m-build.log"
 DESTDIR="$d" cmake --install "$b" 2>&1 | tee "$out/$m-install.log"
 python3 - "$d" "$plasma" <<'PY'
import hashlib,pathlib,sys
stage,plasma=map(pathlib.Path,sys.argv[1:]);src=stage/plasma.relative_to('/')
assert src.is_dir()
for p in stage.rglob('*'):
 if p.is_file() or p.is_symlink():assert src in p.parents,p
for p in src.rglob('*'):
 q=plasma/p.relative_to(src)
 if not q.exists() and not q.is_symlink():continue
 if p.is_symlink():assert q.is_symlink() and p.readlink()==q.readlink(),q
 elif p.is_dir():assert q.is_dir() and not q.is_symlink(),q
 elif p.is_file():assert q.is_file() and not q.is_symlink() and hashlib.sha256(p.read_bytes()).digest()==hashlib.sha256(q.read_bytes()).digest(),q
 else:raise ValueError(p)
PY
 cp -a "$d$plasma/." "$plasma/"
 rm -rf "$b" "$d"
done
# Only an isolated Xvfb / session bus, never the machine's live session.
test -x "$plasma/bin/kwin_x11"
test -f "$plasma/lib/cmake/KWinX11/KWinX11Config.cmake"
test -f "$plasma/lib/cmake/KWinX11DBusInterface/KWinX11DBusInterfaceConfig.cmake"
test -f "$plasma/lib/cmake/Aurorae/AuroraeConfig.cmake"
test -f "$plasma/share/dbus-1/interfaces/kwin_x11_org.kde.KWin.xml"
grep -Fx "ExecStart=$plasma/bin/kwin_x11 --replace" "$plasma/lib/systemd/user/plasma-kwin_x11.service"
ldd "$plasma/bin/kwin_x11" | tee "$out/runtime-ldd.log"
mkdir -m700 "$out/smoke-home" "$out/smoke-runtime"
cat > "$out/kwin-x11-smoke.sh" <<'SMOKE'
#!/usr/bin/env bash
set -euo pipefail
plasma=$1;out=$2
"$plasma/bin/kwin_x11" --version | tee "$out/kwin-version.log"
grep -F '6.6.7' "$out/kwin-version.log"
"$plasma/bin/kwin_x11" --replace >"$out/kwin-runtime.log" 2>&1 &
wm=$!
client=''
cleanup(){ if [[ -n "$client" ]];then kill "$client" 2>/dev/null || :;fi;kill "$wm" 2>/dev/null || :;wait "$wm" 2>/dev/null || :; }
trap cleanup EXIT
for i in $(seq 1 50);do
 kill -0 "$wm"
 if xprop -root _NET_SUPPORTING_WM_CHECK | grep -q 'window id # 0x';then break;fi
 sleep .2
done
xprop -root _NET_SUPPORTING_WM_CHECK | tee "$out/runtime-smoke.log"
wmid=$(xprop -root _NET_SUPPORTING_WM_CHECK | grep -oE '0x[0-9a-f]+' | tail -1)
test -n "$wmid"
xprop -id "$wmid" _NET_WM_NAME | tee -a "$out/runtime-smoke.log"
grep -i kwin "$out/runtime-smoke.log"
xmessage -title Switch-KWin-test -buttons OK 'Native X11 window test' >/dev/null 2>&1 &
client=$!
for i in $(seq 1 30);do
 kill -0 "$wm"
 if xprop -root _NET_CLIENT_LIST | grep -q '0x';then break;fi
 sleep .2
done
xprop -root _NET_CLIENT_LIST | tee -a "$out/runtime-smoke.log"
grep -E '_NET_CLIENT_LIST.*0x' "$out/runtime-smoke.log"
for id in $(xprop -root _NET_CLIENT_LIST | grep -oE '0x[0-9a-f]+');do xprop -id "$id" WM_NAME _NET_WM_NAME;done | tee -a "$out/runtime-smoke.log"
grep -F 'Switch-KWin-test' "$out/runtime-smoke.log"
gdbus call --session --dest org.kde.KWin --object-path /KWin --method org.freedesktop.DBus.Peer.Ping | tee -a "$out/runtime-smoke.log"
kill -0 "$wm"
echo 'Native KWin X11 managed a real X11 window and answered its private session D-Bus' | tee -a "$out/runtime-smoke.log"
SMOKE
HOME="$out/smoke-home" XDG_CONFIG_HOME="$out/smoke-home/.config" XDG_CACHE_HOME="$out/smoke-home/.cache" XDG_RUNTIME_DIR="$out/smoke-runtime" XDG_CONFIG_DIRS="$plasma/etc/xdg:/etc/xdg" dbus-run-session -- xvfb-run -a -s '-screen 0 1280x720x24 +extension GLX +extension RANDR +extension COMPOSITE' env QT_QPA_PLATFORM=xcb LIBGL_ALWAYS_SOFTWARE=1 bash "$out/kwin-x11-smoke.sh" "$plasma" "$out"
python3 - "$base" "$prefix" "$out" <<'PY'
import pathlib,sys,hashlib,re,subprocess
base,prefix,out=map(pathlib.Path,sys.argv[1:]);base=base/prefix.relative_to('/')
def digest(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
for p in base.rglob('*'):
 q=prefix/p.relative_to(base)
 if p.is_symlink():assert q.is_symlink() and p.readlink()==q.readlink(),p
 elif p.is_file():assert digest(p)==digest(q),p
for p in prefix.rglob('*'):
 if p.is_file() or p.is_symlink():
  q=base/p.relative_to(prefix)
  if not q.exists() and not q.is_symlink():assert p.relative_to(prefix).parts[0]=='plasma-6.6.7',p
counts={};pf=prefix/'plasma-6.6.7';pfx=str(prefix)
abi_pattern=r'(?:GLIBCXX|CXXABI)_[A-Za-z0-9_.]+'
stdabi=set(re.findall(abi_pattern,(out/'noble-libstdcxx-versions.log').read_text()))
with (out/'payload.sha256').open('w') as f,(out/'new-elf-ldd.log').open('w') as l:
 for p in sorted(prefix.rglob('*')):
  if not p.is_file() or p.is_symlink():continue
  f.write(f'{digest(p)}  {p.relative_to("/")}\n')
  with p.open('rb') as q:
   if q.read(4)!=b'\x7fELF':continue
  assert 'AArch64' in subprocess.check_output(['readelf','-h',p],text=True),p
  v=subprocess.check_output(['readelf','--version-info',p],text=True)
  assert all(tuple(map(int,x))<=(2,39) for x in re.findall(r'GLIBC_(\d+)\.(\d+)',v)),p
  k=p.relative_to(prefix).parts[0];counts[k]=counts.get(k,0)+1
  if pf not in p.parents:continue
  needed=set(re.findall(abi_pattern,v));assert needed<=stdabi,(p,needed-stdabi)
  dynamic=subprocess.check_output(['readelf','-d',p],text=True)
  if '(NEEDED)' not in dynamic:continue
  r=subprocess.check_output(['ldd',p],text=True);l.write(str(p)+'\n'+r+'\n');assert 'not found' not in r,p
  for name,link in re.findall(r'(libQt6\S+|libKF6\S+|libKDecoration3\S+|libPlasmaActivities\S+|libKWayland\S+|libLayerShellQt\S+|libKScreen\S+|libKNightTime\S+|libPlasma\S+|libKPipeWire\S+|libKGlobalAccelD\S+|libbreeze\S+|libdisplay-info\S+|libKirigamiAddons\S+|libpolkit-qt6\S+|libKSysGuard\S+|libPlasma5Support\S+|libKScreenLocker\S+|libkwin\S+|libQCoro6\S+|libqaccessibilityclient\S+)\s+=>\s+(\S+)',r):
   if name.startswith('libQt6'):expect=[pfx+'/qt-6.10.3/lib/']
   elif name.startswith(('libQCoro6','libqaccessibilityclient')):expect=[pfx+'/plasma-extras-6.6.7/lib/']
   elif name.startswith(('libKF6PulseAudioQt','libdisplay-info','libKirigamiAddons')):expect=[pfx+'/plasma-helpers-6.6.7/lib/']
   elif name.startswith('libKF6') and not name.startswith('libKF6Screen') or name.startswith('libpolkit-qt6'):expect=[pfx+'/kf6-6.24.1/lib/']
   else:expect=[pfx+'/plasma-6.6.7/lib/']
   assert any(link.startswith(x) for x in expect),(p,name,link)
print('ARM64 ELFs per component prefix:',counts)
assert counts.get('qt-6.10.3')==317 and counts.get('wayland-1.26.0')==5 and counts.get('kf6-6.24.1')==320 and counts.get('plasma-6.6.7',0)>106 and counts.get('plasma-extras-6.6.7')==6 and counts.get('plasma-helpers-6.6.7')==20
PY
tar -C / -czf "$out/plasma-kwin-combined-payload.tar.gz" opt/switch-plasma6/qt-6.10.3 opt/switch-plasma6/wayland-1.26.0 opt/switch-plasma6/kf6-6.24.1 opt/switch-plasma6/plasma-6.6.7 opt/switch-plasma6/plasma-helpers-6.6.7 opt/switch-plasma6/plasma-extras-6.6.7
cp "$source/VERIFIED-PLASMA-KWIN-SOURCES.json" "$out/"
cp -a "$source/corresponding-source" "$out/"
cp "$source"/*-signature.log "$out/"
