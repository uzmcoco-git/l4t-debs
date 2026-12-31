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
qt=$prefix/qt-6.10.3;wl=$prefix/wayland-1.26.0;kf=$prefix/kf6-6.24.1;plasma=$prefix/plasma-6.6.7;helpers=$prefix/plasma-helpers-6.6.7
test ! -e "$prefix"
sudo install -d -m 0755 -o "$(id -u)" -g "$(id -g)" "$prefix"
cp -a "$base$qt" "$qt";cp -a "$base$wl" "$wl";cp -a "$base$kf" "$kf";cp -a "$base$plasma" "$plasma";cp -a "$base$helpers" "$helpers"
unset QT_PLUGIN_PATH QML2_IMPORT_PATH QML_IMPORT_PATH QT_QPA_PLATFORM LD_LIBRARY_PATH CMAKE_PREFIX_PATH LD_PRELOAD
export PATH="$plasma/bin:$helpers/bin:$kf/bin:$qt/bin:$qt/libexec:$wl/bin:$PATH"
export PKG_CONFIG_PATH="$helpers/share/pkgconfig:$helpers/lib/pkgconfig:$plasma/share/pkgconfig:$plasma/lib/pkgconfig:$kf/share/pkgconfig:$kf/lib/pkgconfig:$qt/lib/pkgconfig:$wl/lib/pkgconfig"
export CMAKE_PREFIX_PATH="$plasma:$helpers:$kf:$qt:$wl" CC=gcc-14 CXX=g++-14 SOURCE_DATE_EPOCH=1798632000
"$qt/bin/qtpaths" --qt-version | grep -Fx 6.10.3
pkg-config --modversion wayland-client | grep -Fx 1.26.0
for mod in Qt6Core Qt6Gui Qt6DBus Qt6Widgets Qt6WaylandClient Qt6Positioning;do
 pkg-config --modversion "$mod" | grep -Fx 6.10.3
 pkg-config --variable=pcfiledir "$mod" | grep -Fx "$qt/lib/pkgconfig"
done
# Preserve the installed helper service's own path and generated KAuth policy,
# without writing to or mutating the previously accepted KF prefix.
python3 - "$source" "$out" <<'PATCH'
import pathlib,sys,difflib,json
source,out=map(pathlib.Path,sys.argv[1:])
changes=[]
p=source/'libksysguard-6.6.7/CMakeLists.txt';old=p.read_text()
anchor='find_package(KF6 ${KF6_MIN_VERSION} REQUIRED COMPONENTS CoreAddons Config I18n Auth Service Package NewStuff Solid)'
assert old.count(anchor)==1
new=old.replace(anchor,anchor+'\n# Private SDK staging: keep this consumer policy and helper path in its own prefix.\nset(KAUTH_POLICY_FILES_INSTALL_DIR "${CMAKE_INSTALL_FULL_DATADIR}/polkit-1/actions")\nset(KAUTH_HELPER_INSTALL_ABSOLUTE_DIR "${CMAKE_INSTALL_PREFIX}/${KAUTH_HELPER_INSTALL_DIR}")')
p.write_text(new);changes.extend(difflib.unified_diff(old.splitlines(True),new.splitlines(True),fromfile=str(p.relative_to(source)),tofile=str(p.relative_to(source))))
p=source/'libksysguard-6.6.7/processcore/plugins/network/helper/CMakeLists.txt';old=p.read_text()
anchor='if (Libcap_FOUND)';assert old.count(anchor)==1
new=old.replace(anchor,'# Never grant capabilities in a build artifact. The final DEB must explicitly configure this on installation.\noption(SWITCH_PRIVATE_STAGING "Defer network helper file capability to DEB installation" OFF)\nif (Libcap_FOUND AND NOT SWITCH_PRIVATE_STAGING)')
p.write_text(new);changes.extend(difflib.unified_diff(old.splitlines(True),new.splitlines(True),fromfile=str(p.relative_to(source)),tofile=str(p.relative_to(source))))
(out/'stage3-patches.log').write_text(''.join(changes))
(out/'privilege-packaging-receipt.json').write_text(json.dumps({'kauth_helper':'org.kde.ksysguard.processlisthelper, upstream root DBus activation and unchanged polkit actions; only private prefix paths relocated, not activated in CI','network_helper':'upstream CAP_NET_RAW=+ep capability deferred; no setcap in CI. Preserve scope via explicit approved DEB install script and remove on uninstall, validate exact path/mode/owner before applying.','screenlocker':'PAM service kde; preserve stock distro authentication policy; no installation or lock test until device gates.'},indent=2)+'\n')
PATCH
for m in libksysguard plasma5support kscreenlocker;do
 b="$out/build-$m";d="$out/stage-$m";mkdir "$d"
 extra=()
 case "$m" in
  libksysguard) extra=(-DENABLE_KAUTH_HELPER=ON -DSWITCH_PRIVATE_STAGING=ON);;
  plasma5support) extra=(-DWITH_X11=ON);;
  kscreenlocker) extra=(-DKSCREENLOCKER_PAM_SERVICE=kde);;
 esac
 cmake -S "$source/$m-6.6.7" -B "$b" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$plasma" \
  -DCMAKE_PREFIX_PATH="$plasma;$helpers;$kf;$qt;$wl" -DCMAKE_INSTALL_RPATH="$plasma/lib;$helpers/lib;$kf/lib;$qt/lib;$wl/lib" \
  -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF -DCMAKE_INSTALL_LIBDIR=lib \
  -DQT_MAJOR_VERSION=6 -DBUILD_TESTING=OFF -DBUILD_QCH=OFF -DKDE_INSTALL_USE_QT_SYS_PATHS=OFF \
  -DKDE_INSTALL_LIBDIR=lib -DKDE_INSTALL_QTPLUGINDIR=lib/qt6/plugins -DKDE_INSTALL_QMLDIR=lib/qt6/qml \
  -DKDE_INSTALL_SYSCONFDIR=etc -DKDE_INSTALL_AUTOSTARTDIR=etc/xdg/autostart -DKDE_INSTALL_DBUSDIR=share/dbus-1 -DKDE_INSTALL_DBUSSYSTEMSERVICEDIR=share/dbus-1/system-services -DKDE_INSTALL_SYSTEMDUSERUNITDIR=lib/systemd/user -DKDE_INSTALL_DBUSSERVICEDIR=share/dbus-1/services \
  "${extra[@]}" 2>&1 | tee "$out/$m-configure.log"
 cmake --build "$b" --parallel 2 2>&1 | tee "$out/$m-build.log"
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
# Verify installed helper and its exact service/policy; never activate either in CI.
helper="$plasma/lib/libexec/kf6/kauth/ksysguardprocesslist_helper"
test -x "$helper"
service="$plasma/share/dbus-1/system-services/org.kde.ksysguard.processlisthelper.service"
policy="$plasma/share/polkit-1/actions/org.kde.ksysguard.processlisthelper.policy"
test -f "$service";test -f "$policy"
grep -Fx "Exec=$helper" "$service"
grep -Fx 'User=root' "$service"
test -f "$plasma/share/dbus-1/system.d/org.kde.ksysguard.processlisthelper.conf"
test -x "$plasma/lib/libexec/ksysguard/ksgrd_network_helper"
# The uninstalled package must not include effective file capabilities.
test -z "$(getcap "$plasma/lib/libexec/ksysguard/ksgrd_network_helper")"
test -x "$plasma/lib/libexec/kscreenlocker_greet"
grep -F 'The PAM service used by KScreenLocker will be "kde"' "$out/kscreenlocker-configure.log"
find "$plasma" -type f \( -iname '*ksysguard*.so*' -o -iname '*plasma5support*.so*' -o -iname '*kscreenlocker*.so*' -o -name ksysguardprocesslist_helper -o -name ksgrd_network_helper -o -name kscreenlocker_greet \) | tee "$out/stage3-components.log"
mkdir "$out/smoke"
cat > "$out/smoke/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.27)
project(PlasmaStage3Smoke LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
find_package(Qt6 6.10.3 EXACT CONFIG REQUIRED COMPONENTS Core Gui Widgets Quick Qml QuickControls2)
find_package(KSysGuard 6.6.7 EXACT CONFIG REQUIRED)
find_package(Plasma5Support 6.6.7 EXACT CONFIG REQUIRED)
find_package(KScreenLocker 6.6.7 EXACT CONFIG REQUIRED)
find_package(QQC2BreezeStyle 6.6.7 EXACT CONFIG REQUIRED)
add_executable(smoke smoke.cpp)
target_link_libraries(smoke PRIVATE Qt6::Core Qt6::Gui Qt6::Widgets Qt6::Quick Qt6::Qml Qt6::QuickControls2)
CMAKE
cat > "$out/smoke/Window.qml" <<'QML'
import QtQuick
import QtQuick.Controls
ApplicationWindow {
    visible: true
    width: 640
    height: 360
    title: "Switch Plasma"
    Column {
        anchors.centerIn: parent
        spacing: 12
        Button { objectName: "testButton"; text: "Switch Plasma" }
    }
}
QML
cat > "$out/smoke/smoke.cpp" <<'CPP'
#include <QApplication>
#include <QStyleFactory>
#include <QStyle>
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
#include <memory>
int main(int argc,char **argv){
 QApplication app(argc,argv);
 if(QString::fromLatin1(qVersion())!="6.10.3"||argc!=2)return 1;
 std::unique_ptr<QStyle> style(QStyleFactory::create("Breeze"));
 if(!style)return 2;
 QLibrary stats("/opt/switch-plasma6/plasma-6.6.7/lib/libKSysGuardSystemStats.so");
 QLibrary support("/opt/switch-plasma6/plasma-6.6.7/lib/libPlasma5Support.so");
 QLibrary locker("/opt/switch-plasma6/plasma-6.6.7/lib/libKScreenLocker.so");
 if(!stats.load()||!support.load()||!locker.load()){
   qCritical()<<stats.errorString()<<support.errorString()<<locker.errorString();return 3;
 }
 QQuickStyle::setStyle("org.kde.breeze");
 QQmlApplicationEngine engine;
 bool errors=false;
 QObject::connect(&engine,&QQmlEngine::warnings,&app,[&](const QList<QQmlError> &warnings){
   for(const auto &w:warnings){qWarning()<<w.toString();const auto s=w.description();if(s.contains("TypeError")||s.contains("ReferenceError"))errors=true;}
 });
 engine.load(QUrl::fromLocalFile(QString::fromLocal8Bit(argv[1])));
 if(engine.rootObjects().size()!=1)return 4;
 auto *window=qobject_cast<QQuickWindow*>(engine.rootObjects().first());
 if(!window||!window->findChild<QObject*>("testButton"))return 5;
 QTimer::singleShot(1000,&app,[&](){
  auto img=window->grabWindow();
  if(errors||img.isNull()||img.width()<640||img.height()<360||QQuickStyle::name()!="org.kde.breeze"){qCritical()<<"Window rendering failed"<<errors<<img.size();app.exit(6);return;}
  qInfo()<<"Native Plasma 6.6.7 KSysGuard, Plasma5Support and KScreenLocker libraries loaded without starting services; parented Breeze window rendered";
  app.exit(0);
 });
 return app.exec();
}
CPP
cmake -S "$out/smoke" -B "$out/smoke-build" -G Ninja -DCMAKE_PREFIX_PATH="$plasma;$helpers;$kf;$qt;$wl" -DCMAKE_BUILD_RPATH="$plasma/lib;$helpers/lib;$kf/lib;$qt/lib;$wl/lib"
cmake --build "$out/smoke-build" --parallel 2
export QT_PLUGIN_PATH="$plasma/lib/qt6/plugins:$helpers/lib/qt6/plugins:$kf/lib/qt6/plugins:$qt/plugins" QML2_IMPORT_PATH="$plasma/lib/qt6/qml:$helpers/lib/qt6/qml:$kf/lib/qt6/qml:$qt/qml" QML_IMPORT_PATH="$plasma/lib/qt6/qml:$helpers/lib/qt6/qml:$kf/lib/qt6/qml:$qt/qml" XDG_DATA_DIRS="$plasma/share:$helpers/share:$kf/share:/usr/share"
ldd "$out/smoke-build/smoke" | tee "$out/runtime-ldd.log"
mkdir -m700 "$out/smoke-home" "$out/smoke-runtime"
HOME="$out/smoke-home" XDG_RUNTIME_DIR="$out/smoke-runtime" dbus-run-session -- xvfb-run -a env QT_QPA_PLATFORM=xcb QT_QUICK_BACKEND=software "$out/smoke-build/smoke" "$out/smoke/Window.qml" 2>&1 | tee "$out/runtime-smoke.log"
python3 - "$base" "$prefix" "$out" <<'PY'
import pathlib,sys,hashlib,re,subprocess
base,prefix,out=map(pathlib.Path,sys.argv[1:]);base=base/prefix.relative_to('/')
def digest(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
for p in base.rglob('*'):
 q=prefix/p.relative_to(base)
 if p.is_symlink():assert q.is_symlink() and p.readlink()==q.readlink(),p
 elif p.is_file():assert digest(p)==digest(q),p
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
  for name,link in re.findall(r'(libQt6\S+|libKF6\S+|libKDecoration3\S+|libPlasmaActivities\S+|libKWayland\S+|libLayerShellQt\S+|libKScreen\S+|libKNightTime\S+|libPlasma\S+|libKPipeWire\S+|libKGlobalAccelD\S+|libbreeze\S+|libdisplay-info\S+|libKirigamiAddons\S+|libpolkit-qt6\S+|libKSysGuard\S+|libPlasma5Support\S+|libKScreenLocker\S+)\s+=>\s+(\S+)',r):
   if name.startswith('libQt6'):expect=[pfx+'/qt-6.10.3/lib/']
   elif name.startswith(('libKF6PulseAudioQt','libdisplay-info','libKirigamiAddons')):expect=[pfx+'/plasma-helpers-6.6.7/lib/']
   elif name.startswith('libKF6') and not name.startswith('libKF6Screen') or name.startswith('libpolkit-qt6'):expect=[pfx+'/kf6-6.24.1/lib/']
   else:expect=[pfx+'/plasma-6.6.7/lib/']
   assert any(link.startswith(x) for x in expect),(p,name,link)
print('ARM64 ELFs per component prefix:',counts)
assert counts.get('qt-6.10.3')==317 and counts.get('wayland-1.26.0')==5 and counts.get('kf6-6.24.1')==320 and counts.get('plasma-6.6.7',0)>61 and counts.get('plasma-helpers-6.6.7')==20
PY
tar -C / -czf "$out/plasma-stage3-combined-payload.tar.gz" opt/switch-plasma6/qt-6.10.3 opt/switch-plasma6/wayland-1.26.0 opt/switch-plasma6/kf6-6.24.1 opt/switch-plasma6/plasma-6.6.7 opt/switch-plasma6/plasma-helpers-6.6.7
cp "$source/VERIFIED-PLASMA-STAGE3-SOURCES.json" "$out/"
cp -a "$source/corresponding-source" "$out/"
cp "$source"/*-signature.log "$out/"
cp "$out/smoke/Window.qml" "$out/window-smoke.qml"
