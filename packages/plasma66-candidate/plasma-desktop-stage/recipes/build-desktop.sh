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
# KWin X11's real config advertises an InputDevice XML that it does not
# install because its Wayland libinput backend is absent. Generate the exact
# matching upstream interface from the signed KWin 6.6.7 header using the
# same Qt qdbuscpp2xml -A invocation as upstream; client only, no service.
test ! -e "$plasma/share/dbus-1/interfaces/kwin_x11_org.kde.kwin.InputDevice.xml"
"$qt/bin/qdbuscpp2xml" -A "$source/kwin-6.6.7/src/backends/libinput/device.h" -o "$out/org.kde.kwin.InputDevice.xml"
python3 - "$out/org.kde.kwin.InputDevice.xml" <<'PYXML'
import xml.etree.ElementTree as ET,sys
x=ET.parse(sys.argv[1]).getroot()
iface=x.find(".//interface[@name='org.kde.KWin.InputDevice']")
assert iface is not None
assert {'keyboard','pointer','touchpad','touch','name','calibrationMatrix'} <= {p.attrib['name'] for p in iface.findall('property')}
PYXML
mkdir "$source/plasma-desktop-6.6.7/switch-reference"
cp "$out/org.kde.kwin.InputDevice.xml" "$source/plasma-desktop-6.6.7/switch-reference/"
# Use the authentic KWin X11 interface export, retain other upstream build options.
python3 - "$source" "$out" <<'PATCH'
import pathlib,sys,difflib,json
source,out=map(pathlib.Path,sys.argv[1:])
p=source/'plasma-desktop-6.6.7/CMakeLists.txt';old=p.read_text()
anchor='find_package(KWinDBusInterface CONFIG REQUIRED)';assert old.count(anchor)==1
new=old.replace(anchor,'option(SWITCH_X11_INTERFACES "Use the native KWin X11 D-Bus interface export" OFF)\nif(SWITCH_X11_INTERFACES)\n    find_package(KWinX11DBusInterface CONFIG REQUIRED)\n    if(NOT EXISTS "${KWIN_INPUTDEVICE_INTERFACE}")\n        set(KWIN_INPUTDEVICE_INTERFACE "${CMAKE_CURRENT_SOURCE_DIR}/switch-reference/org.kde.kwin.InputDevice.xml")\n    endif()\nelse()\n    '+anchor+'\nendif()')
p.write_text(new)
(out/'desktop-patches.log').write_text(''.join(difflib.unified_diff(old.splitlines(True),new.splitlines(True),fromfile=str(p.relative_to(source)),tofile=str(p.relative_to(source)))))
(out/'desktop-packaging-receipt.json').write_text(json.dumps({'source_patch':'Use actual KWin X11 export; missing InputDevice client XML generated with upstream Qt qdbuscpp2xml -A from signed same-version KWin libinput device.h without fabricating a server. Wayland-specific input KCM source options retained but not claimed functional on X11. Only X11 login entry.','kauth':'Use upstream INSTALL_BROKEN_KAUTH_POLICY_FILES staging destination; no policy activation and no change to actions','base_link':'One known absolute internal lookandfeeltool link normalized by input verifier to relative equivalent; original destination unchanged','scope':'Core shell test in isolated Xvfb/D-Bus; not physical Switch or full login manager test; optional AccountsQt6/KAccounts6 and PackageKitQt6 to be reviewed before release'},indent=2)+'\n')
PATCH
for m in plasma-desktop systemsettings;do
 b="$out/build-$m";d="$out/stage-$m";mkdir "$d"
 extra=()
 case "$m" in
  plasma-desktop) extra=(-DSWITCH_X11_INTERFACES=ON -DINSTALL_BROKEN_KAUTH_POLICY_FILES=ON -DBUILD_DOC=ON -DBUILD_KCM_MOUSE_X11=ON -DBUILD_KCM_MOUSE_KWIN_WAYLAND=ON -DBUILD_KCM_TOUCHPAD_X11=ON -DBUILD_KCM_TOUCHPAD_KWIN_WAYLAND=ON -DBUILD_KCM_TABLET=ON);;
 esac
 cmake -S "$source/$m-6.6.7" -B "$b" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$plasma" \
  -DCMAKE_PREFIX_PATH="$plasma;$extras;$helpers;$kf;$qt;$wl" -DCMAKE_INSTALL_RPATH="$plasma/lib;$extras/lib;$helpers/lib;$kf/lib;$qt/lib;$wl/lib" \
  -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF -DCMAKE_INSTALL_LIBDIR=lib \
  -DQT_MAJOR_VERSION=6 -DBUILD_TESTING=OFF -DBUILD_QCH=OFF -DKDE_INSTALL_USE_QT_SYS_PATHS=OFF \
  -DKDE_INSTALL_LIBDIR=lib -DKDE_INSTALL_QTPLUGINDIR=lib/qt6/plugins -DKDE_INSTALL_QMLDIR=lib/qt6/qml \
  -DKDE_INSTALL_SYSCONFDIR=etc -DKDE_INSTALL_AUTOSTARTDIR=etc/xdg/autostart -DKDE_INSTALL_DBUSDIR=share/dbus-1 -DKDE_INSTALL_DBUSSYSTEMSERVICEDIR=share/dbus-1/system-services -DKDE_INSTALL_SYSTEMDUSERUNITDIR=lib/systemd/user -DKDE_INSTALL_DBUSSERVICEDIR=share/dbus-1/services \
  "${extra[@]}" 2>&1 | tee "$out/$m-configure.log"
 if [[ "$m" == plasma-desktop ]];then
  grep -Fx 'SWITCH_X11_INTERFACES:BOOL=ON' "$b/CMakeCache.txt"
  grep -E 'KWinX11DBusInterface_DIR:PATH=/opt/switch-plasma6/plasma-6.6.7/' "$b/CMakeCache.txt"
  grep -E 'SDL2_DIR:PATH=/usr/' "$b/CMakeCache.txt"
  cp "$b/CMakeCache.txt" "$out/desktop-cmake-cache.log"
 fi
 cmake --build "$b" --parallel 3 2>&1 | tee "$out/$m-build.log"
 DESTDIR="$d" cmake --install "$b" 2>&1 | tee "$out/$m-install.log"
 python3 - "$d" "$plasma" "$out" "$m" <<'PY'
import hashlib,pathlib,sys,os,json
stage,plasma,out=map(pathlib.Path,sys.argv[1:4]);m=sys.argv[4];src=stage/plasma.relative_to('/')
assert src.is_dir()
files={};links={};converted={}
for p in stage.rglob('*'):
 if p.is_file() or p.is_symlink():assert src in p.parents,p
for p in src.rglob('*'):
 q=plasma/p.relative_to(src)
 if p.is_symlink():
  target=p.readlink()
  if target.is_absolute():
   assert target.is_relative_to(plasma),(p,target)
   new=os.path.relpath(target,q.parent);p.unlink();p.symlink_to(new);converted[str(q)]=str(target)
  links[str(q)]=str(p.readlink())
 elif p.is_file():files[str(q)]=hashlib.sha256(p.read_bytes()).hexdigest()
 if not q.exists() and not q.is_symlink():continue
 if p.is_symlink():assert q.is_symlink() and p.readlink()==q.readlink(),q
 elif p.is_dir():assert q.is_dir() and not q.is_symlink(),q
 elif p.is_file():assert q.is_file() and not q.is_symlink() and hashlib.sha256(p.read_bytes()).digest()==hashlib.sha256(q.read_bytes()).digest(),q
 else:raise ValueError(p)
(out/(m+'-ownership.json')).write_text(json.dumps({'files':files,'links':links,'relocated_absolute_links':converted},indent=2)+'\n')
PY
 cp -a "$d$plasma/." "$plasma/"
 rm -rf "$b" "$d"
done
test -f "$plasma/share/plasma/shells/org.kde.plasma.desktop/metadata.json"
test -f "$plasma/share/plasma/shells/org.kde.plasma.desktop/contents/views/Desktop.qml"
test -x "$plasma/bin/systemsettings"
test -f "$plasma/share/xsessions/plasmax11.desktop"
test ! -e "$plasma/share/wayland-sessions/plasma.desktop"
test -f "$plasma/share/polkit-1/actions/org.kde.kcontrol.kcmclock.policy"
mkdir -m700 "$out/smoke-home" "$out/smoke-runtime"
cat > "$out/desktop-smoke.sh" <<'SMOKE'
#!/usr/bin/env bash
set -euo pipefail
plasma=$1;kf=$2;out=$3
pids=()
cleanup(){ for p in "${pids[@]}";do kill "$p" 2>/dev/null || :;done;for p in "${pids[@]}";do wait "$p" 2>/dev/null || :;done; }
trap cleanup EXIT
"$plasma/bin/plasmashell" --version | tee "$out/plasmashell-version.log"
"$plasma/bin/systemsettings" --version | tee "$out/systemsettings-version.log"
grep -F 6.6.7 "$out/plasmashell-version.log";grep -F 6.6.7 "$out/systemsettings-version.log"
"$kf/bin/kbuildsycoca6" --noincremental > "$out/sycoca-runtime.log" 2>&1
"$plasma/lib/libexec/kactivitymanagerd" > "$out/activity-runtime.log" 2>&1 & pids+=($!)
gdbus wait --session --timeout 15 org.kde.ActivityManager
"$plasma/lib/libexec/kglobalacceld" > "$out/globalaccel-runtime.log" 2>&1 & pids+=($!)
gdbus wait --session --timeout 15 org.kde.kglobalaccel
"$plasma/bin/kwin_x11" --replace > "$out/kwin-runtime.log" 2>&1 & pids+=($!)
gdbus wait --session --timeout 15 org.kde.KWin
"$plasma/bin/plasmashell" --replace > "$out/plasmashell-runtime.log" 2>&1 & shell=$!;pids+=($shell)
gdbus wait --session --timeout 30 org.kde.plasmashell
# Actual native X11 desktop and panel EWMH window types.
for i in $(seq 1 90);do
 kill -0 "$shell"
 for w in $(xprop -root _NET_CLIENT_LIST | grep -oE '0x[0-9a-f]+');do xprop -id "$w" _NET_WM_WINDOW_TYPE WM_CLASS WM_NAME;done > "$out/desktop-windows.log"
 if grep -q '_NET_WM_WINDOW_TYPE_DESKTOP' "$out/desktop-windows.log" && grep -q '_NET_WM_WINDOW_TYPE_DOCK' "$out/desktop-windows.log";then break;fi
 sleep .5
done
cat "$out/desktop-windows.log"
grep -F '_NET_WM_WINDOW_TYPE_DESKTOP' "$out/desktop-windows.log"
grep -F '_NET_WM_WINDOW_TYPE_DOCK' "$out/desktop-windows.log"
"$plasma/bin/systemsettings" > "$out/systemsettings-runtime.log" 2>&1 & settings=$!;pids+=($settings)
for i in $(seq 1 60);do
 kill -0 "$settings"
 if xdotool search --onlyvisible --class systemsettings > "$out/systemsettings-window.log" 2>/dev/null;then break;fi
 sleep .5
done
test -s "$out/systemsettings-window.log"
kill -0 "$shell";kill -0 "$settings"
echo 'Native Plasma Desktop shell produces X11 desktop and panel and System Settings visible window' | tee "$out/runtime-smoke.log"
SMOKE
HOME="$out/smoke-home" XDG_CONFIG_HOME="$out/smoke-home/.config" XDG_CACHE_HOME="$out/smoke-home/.cache" XDG_RUNTIME_DIR="$out/smoke-runtime" XDG_CONFIG_DIRS="$plasma/etc/xdg:$kf/etc/xdg:/etc/xdg" XDG_MENU_PREFIX=plasma- XDG_CURRENT_DESKTOP=KDE XDG_SESSION_TYPE=x11 dbus-run-session -- xvfb-run -a -s '-screen 0 1280x720x24 +extension GLX +extension RANDR +extension COMPOSITE' env QT_QPA_PLATFORM=xcb LIBGL_ALWAYS_SOFTWARE=1 bash "$out/desktop-smoke.sh" "$plasma" "$kf" "$out"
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
assert counts.get('qt-6.10.3')==317 and counts.get('wayland-1.26.0')==5 and counts.get('kf6-6.24.1')==320 and counts.get('plasma-6.6.7',0)>322 and counts.get('plasma-extras-6.6.7')==6 and counts.get('plasma-helpers-6.6.7')==20
PY
tar -C / -czf "$out/plasma-desktop-combined-payload.tar.gz" opt/switch-plasma6/qt-6.10.3 opt/switch-plasma6/wayland-1.26.0 opt/switch-plasma6/kf6-6.24.1 opt/switch-plasma6/plasma-6.6.7 opt/switch-plasma6/plasma-helpers-6.6.7 opt/switch-plasma6/plasma-extras-6.6.7
cp "$source/VERIFIED-PLASMA-DESKTOP-SOURCES.json" "$out/"
cp -a "$source/corresponding-source" "$out/"
cp "$source"/*-signature.log "$out/"
cp "$base/workspace-link-normalization.json" "$out/"
