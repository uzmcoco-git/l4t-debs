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
# Use the real X11 interface export for this X11-priority build. Wayland
# remains source-built where applicable, but is not advertised as a login
# session until its separate compositor has been built and verified.
python3 - "$source" "$out" <<'PATCH'
import pathlib,sys,difflib,json
source,out=map(pathlib.Path,sys.argv[1:]);changes=[]
p=source/'plasma-workspace-6.6.7/CMakeLists.txt';old=p.read_text()
anchor='find_package(KWinDBusInterface CONFIG REQUIRED)';assert old.count(anchor)==1
new=old.replace(anchor,'option(SWITCH_X11_INTERFACES "Use the installed native KWin X11 D-Bus interface export" OFF)\nif(SWITCH_X11_INTERFACES)\n    find_package(KWinX11DBusInterface CONFIG REQUIRED)\nelse()\n    '+anchor+'\nendif()')
p.write_text(new);changes.extend(difflib.unified_diff(old.splitlines(True),new.splitlines(True),fromfile=str(p.relative_to(source)),tofile=str(p.relative_to(source))))
p=source/'plasma-workspace-6.6.7/login-sessions/CMakeLists.txt';old=p.read_text()
anchor='install(FILES\n        ${CMAKE_CURRENT_BINARY_DIR}/plasma.desktop\n        DESTINATION ${KDE_INSTALL_DATADIR}/wayland-sessions\n)';assert old.count(anchor)==1
new=old.replace(anchor,'if(NOT SWITCH_X11_INTERFACES)\n'+anchor+'\nendif()')
p.write_text(new);changes.extend(difflib.unified_diff(old.splitlines(True),new.splitlines(True),fromfile=str(p.relative_to(source)),tofile=str(p.relative_to(source))))
p=source/'ksystemstats-6.6.7/plugins/gpu/CMakeLists.txt';old=p.read_text()
anchor='if (Libcap_FOUND)';assert old.count(anchor)==1
new=old.replace(anchor,'# Preserve the helper binary; do not grant Intel-only CAP_PERFMON to a staged artifact.\n    option(SWITCH_PRIVATE_STAGING "Defer Intel-only file capability" OFF)\n    if (Libcap_FOUND AND NOT SWITCH_PRIVATE_STAGING)')
p.write_text(new);changes.extend(difflib.unified_diff(old.splitlines(True),new.splitlines(True),fromfile=str(p.relative_to(source)),tofile=str(p.relative_to(source))))
(out/'workspace-patches.log').write_text(''.join(changes))
(out/'workspace-packaging-receipt.json').write_text(json.dumps({'kwin_interface':'Use real upstream KWinX11DBusInterfaceConfig export and virtual keyboard XML from compiled X11 KWin, not a dummy Wayland binary; normal upstream path retained with option OFF','sessions':'X11 login entry; keep Wayland startup executable but do not expose incomplete Wayland session','intel_helper':'CAP_PERFMON=+ep not applied during CI; Intel-only helper unnecessary on Tegra and unsupported by stock 4.9 kernel; no capability granted on Switch','localegen_helper':'Build original privileged root helper and policy in private prefix only, do not activate or install real system policy in CI','fontinst_policy':'Use KF6AuthMacros documented INSTALL_BROKEN_KAUTH_POLICY_FILES override to stage the original generated fontinst policy under the Plasma owner prefix, not the immutable KF6 prefix; do not activate policy or alter actions','future_runtime':'KIOExtras/KIOFuse, KExiv2 Qt6 if not found must be supplied/checked for full Gear and wallpaper support; full shell and hardware validation after Plasma Desktop.'},indent=2)+'\n')
PATCH
for m in milou ksystemstats plasma-workspace;do
 b="$out/build-$m";d="$out/stage-$m";mkdir "$d"
 extra=()
 case "$m" in
  ksystemstats) extra=(-DSWITCH_PRIVATE_STAGING=ON);;
  plasma-workspace) extra=(-DWITH_X11_SESSION=ON -DWITH_X11=ON -DINSTALL_SDDM_WAYLAND_SESSION=OFF -DSWITCH_X11_INTERFACES=ON -DBUILD_CAMERAINDICATOR=ON -DUBUNTU_PACKAGEKIT=ON -DUSE_CMAKE_PREFIX=ON -DINSTALL_BROKEN_KAUTH_POLICY_FILES=ON);;
 esac
 cmake -S "$source/$m-6.6.7" -B "$b" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$plasma" \
  -DCMAKE_PREFIX_PATH="$plasma;$extras;$helpers;$kf;$qt;$wl" -DCMAKE_INSTALL_RPATH="$plasma/lib;$extras/lib;$helpers/lib;$kf/lib;$qt/lib;$wl/lib" \
  -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF -DCMAKE_INSTALL_LIBDIR=lib \
  -DQT_MAJOR_VERSION=6 -DBUILD_TESTING=OFF -DBUILD_QCH=OFF -DKDE_INSTALL_USE_QT_SYS_PATHS=OFF \
  -DKDE_INSTALL_LIBDIR=lib -DKDE_INSTALL_QTPLUGINDIR=lib/qt6/plugins -DKDE_INSTALL_QMLDIR=lib/qt6/qml \
  -DKDE_INSTALL_SYSCONFDIR=etc -DKDE_INSTALL_AUTOSTARTDIR=etc/xdg/autostart -DKDE_INSTALL_DBUSDIR=share/dbus-1 -DKDE_INSTALL_DBUSSYSTEMSERVICEDIR=share/dbus-1/system-services -DKDE_INSTALL_SYSTEMDUSERUNITDIR=lib/systemd/user -DKDE_INSTALL_DBUSSERVICEDIR=share/dbus-1/services \
  "${extra[@]}" 2>&1 | tee "$out/$m-configure.log"
 if [[ "$m" == plasma-workspace ]];then
  grep -Fx "WITH_X11_SESSION:BOOL=ON" "$b/CMakeCache.txt"
  grep -Fx "SWITCH_X11_INTERFACES:BOOL=ON" "$b/CMakeCache.txt"
  grep -E "KWinX11DBusInterface_DIR:PATH=/opt/switch-plasma6/plasma-6.6.7/" "$b/CMakeCache.txt"
  grep -E "QCoro6_DIR:PATH=/opt/switch-plasma6/plasma-extras-6.6.7/" "$b/CMakeCache.txt"
  cp "$b/CMakeCache.txt" "$out/workspace-cmake-cache.log"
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
# Verify actual session entry and exported libraries, not a full session before
# plasma-desktop supplies the org.kde.plasma.desktop shell package.
test -x "$plasma/bin/plasmashell"
test -x "$plasma/bin/startplasma-x11"
test -x "$plasma/bin/ksystemstats"
test -x "$plasma/lib/libexec/ksystemstats_intel_helper"
test -z "$(getcap "$plasma/lib/libexec/ksystemstats_intel_helper")"
test -f "$plasma/lib/qt6/qml/org/kde/milou/qmldir"
test -f "$plasma/share/polkit-1/actions/org.kde.fontinst.policy"
test -x "$plasma/lib/libexec/kf6/kauth/fontinst_helper"
test -f "$plasma/share/dbus-1/system-services/org.kde.fontinst.service"
grep -Fx "Exec=$plasma/bin/startplasma-x11" "$plasma/share/xsessions/plasmax11.desktop"
test ! -e "$plasma/share/wayland-sessions/plasma.desktop"
for name in LibKWorkspace LibKLookAndFeel LibNotificationManager LibTaskManager KRunnerAppDBusInterface KSMServerDBusInterface;do
 test -f "$plasma/lib/cmake/$name/${name}Config.cmake"
done
mkdir "$out/smoke"
cat > "$out/smoke/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.27)
project(PlasmaWorkspaceSmoke LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 23)
find_package(Qt6 6.10.3 EXACT CONFIG REQUIRED COMPONENTS Core Gui Widgets Quick Qml QuickControls2)
find_package(LibKWorkspace 6.6.7 EXACT CONFIG REQUIRED)
find_package(LibKLookAndFeel 6.6.7 EXACT CONFIG REQUIRED)
find_package(LibNotificationManager 6.6.7 EXACT CONFIG REQUIRED)
find_package(LibTaskManager 6.6.7 EXACT CONFIG REQUIRED)
add_executable(smoke smoke.cpp)
target_link_libraries(smoke PRIVATE Qt6::Core Qt6::Gui Qt6::Widgets Qt6::Quick Qt6::Qml Qt6::QuickControls2)
CMAKE
cat > "$out/smoke/Window.qml" <<'QML'
import QtQuick
import QtQuick.Controls
import org.kde.milou
ApplicationWindow {
    visible: true
    width: 640
    height: 360
    ResultsModel { objectName: "milouModel" }
    Column {
        anchors.centerIn: parent
        spacing: 12
        Label { text: "Switch Plasma Workspace" }
        Button { objectName: "testButton"; text: "Milou" }
    }
}
QML
cat > "$out/smoke/smoke.cpp" <<'CPP'
#include <QApplication>
#include <QQuickStyle>
#include <QQmlApplicationEngine>
#include <QQuickWindow>
#include <QImage>
#include <QQmlError>
#include <QQmlEngine>
#include <QUrl>
#include <QTimer>
#include <QLibrary>
#include <QDebug>
int main(int argc,char **argv){
 QApplication app(argc,argv);
 if(QString::fromLatin1(qVersion())!="6.10.3"||argc!=2)return 1;
 QLibrary wk("/opt/switch-plasma6/plasma-6.6.7/lib/libkworkspace6.so");
 QLibrary look("/opt/switch-plasma6/plasma-6.6.7/lib/libklookandfeel.so");
 QLibrary notification("/opt/switch-plasma6/plasma-6.6.7/lib/libnotificationmanager.so");
 QLibrary task("/opt/switch-plasma6/plasma-6.6.7/lib/libtaskmanager.so");
 for(QLibrary *l:{&wk,&look,&notification,&task})if(!l->load()){qCritical()<<l->errorString();return 2;}
 QQuickStyle::setStyle("org.kde.breeze");
 QQmlApplicationEngine engine;
 bool errors=false;
 QObject::connect(&engine,&QQmlEngine::warnings,&app,[&](const QList<QQmlError> &warnings){
   for(const auto &w:warnings){qWarning()<<w.toString();const auto s=w.description();if(s.contains("TypeError")||s.contains("ReferenceError"))errors=true;}
 });
 engine.load(QUrl::fromLocalFile(QString::fromLocal8Bit(argv[1])));
 if(engine.rootObjects().size()!=1)return 4;
 auto *window=qobject_cast<QQuickWindow*>(engine.rootObjects().first());
 if(!window||!window->findChild<QObject*>("milouModel")||!window->findChild<QObject*>("testButton"))return 5;
 QTimer::singleShot(1000,&app,[&](){
  auto img=window->grabWindow();
  if(errors||img.isNull()||img.width()<640||img.height()<360){qCritical()<<"Window rendering failed"<<errors<<img.size();app.exit(6);return;}
  qInfo()<<"Native Plasma Workspace libraries loaded and real Milou ResultsModel rendered in a parented Breeze window";
  app.exit(0);
 });
 return app.exec();
}
CPP
cmake -S "$out/smoke" -B "$out/smoke-build" -G Ninja -DCMAKE_PREFIX_PATH="$plasma;$extras;$helpers;$kf;$qt;$wl" -DCMAKE_BUILD_RPATH="$plasma/lib;$extras/lib;$helpers/lib;$kf/lib;$qt/lib;$wl/lib"
cmake --build "$out/smoke-build" --parallel 2
ldd "$plasma/bin/plasmashell" | tee "$out/runtime-ldd.log"
mkdir -m700 "$out/smoke-home" "$out/smoke-runtime"
cat > "$out/workspace-smoke.sh" <<'SMOKE'
#!/usr/bin/env bash
set -euo pipefail
plasma=$1;out=$2
"$plasma/bin/plasmashell" --version | tee "$out/plasmashell-version.log"
grep -F '6.6.7' "$out/plasmashell-version.log"
"$plasma/bin/ksystemstats" --help | tee "$out/ksystemstats-help.log"
grep -F -- '--remain' "$out/ksystemstats-help.log"
"$plasma/lib/libexec/kglobalacceld" > "$out/kglobalacceld-runtime.log" 2>&1 &
accel=$!
wm='';cleanup(){ if [[ -n "$wm" ]];then kill "$wm" 2>/dev/null || :;fi;kill "$accel" 2>/dev/null || :;wait "$accel" 2>/dev/null || :; }
trap cleanup EXIT
gdbus wait --session --timeout 10 org.kde.kglobalaccel
"$plasma/bin/kwin_x11" --replace > "$out/workspace-kwin-runtime.log" 2>&1 &
wm=$!
for i in $(seq 1 50);do
 kill -0 "$wm"
 if xprop -root _NET_SUPPORTING_WM_CHECK | grep -q 'window id # 0x';then break;fi
 sleep .2
done
xprop -root _NET_SUPPORTING_WM_CHECK | tee "$out/workspace-wm-smoke.log"
grep -F 'window id # 0x' "$out/workspace-wm-smoke.log"
gdbus call --session --dest org.kde.KWin --object-path /KWin --method org.freedesktop.DBus.Peer.Ping
env QT_QUICK_BACKEND=software "$out/smoke-build/smoke" "$out/smoke/Window.qml" 2>&1 | tee "$out/runtime-smoke.log"
kill -0 "$wm";kill -0 "$accel"
! grep -F 'module "org.kde.milou" is not installed' "$out/workspace-kwin-runtime.log"
SMOKE
HOME="$out/smoke-home" XDG_CONFIG_HOME="$out/smoke-home/.config" XDG_CACHE_HOME="$out/smoke-home/.cache" XDG_RUNTIME_DIR="$out/smoke-runtime" XDG_CONFIG_DIRS="$plasma/etc/xdg:/etc/xdg" XDG_MENU_PREFIX=plasma- XDG_CURRENT_DESKTOP=KDE dbus-run-session -- xvfb-run -a -s '-screen 0 1280x720x24 +extension GLX +extension RANDR +extension COMPOSITE' env QT_QPA_PLATFORM=xcb LIBGL_ALWAYS_SOFTWARE=1 bash "$out/workspace-smoke.sh" "$plasma" "$out"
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
assert counts.get('qt-6.10.3')==317 and counts.get('wayland-1.26.0')==5 and counts.get('kf6-6.24.1')==320 and counts.get('plasma-6.6.7',0)>156 and counts.get('plasma-extras-6.6.7')==6 and counts.get('plasma-helpers-6.6.7')==20
PY
tar -C / -czf "$out/plasma-workspace-combined-payload.tar.gz" opt/switch-plasma6/qt-6.10.3 opt/switch-plasma6/wayland-1.26.0 opt/switch-plasma6/kf6-6.24.1 opt/switch-plasma6/plasma-6.6.7 opt/switch-plasma6/plasma-helpers-6.6.7 opt/switch-plasma6/plasma-extras-6.6.7
cp "$source/VERIFIED-PLASMA-WORKSPACE-SOURCES.json" "$out/"
cp -a "$source/corresponding-source" "$out/"
cp "$source"/*-signature.log "$out/"
cp "$out/smoke/Window.qml" "$out/workspace-smoke.qml"
