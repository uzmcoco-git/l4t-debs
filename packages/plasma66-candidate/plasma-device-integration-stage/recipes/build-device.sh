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
device=$prefix/plasma-device-6.6.7;mkdir "$device"
export PATH="$device/bin:$PATH" PKG_CONFIG_PATH="$device/lib/pkgconfig:$device/share/pkgconfig:$PKG_CONFIG_PATH" CMAKE_PREFIX_PATH="$device:$CMAKE_PREFIX_PATH"
export QT_PLUGIN_PATH="$device/lib/qt6/plugins:$QT_PLUGIN_PATH" QML2_IMPORT_PATH="$device/lib/qt6/qml:$QML2_IMPORT_PATH" QML_IMPORT_PATH="$device/lib/qt6/qml:$QML_IMPORT_PATH" XDG_DATA_DIRS="$device/share:$XDG_DATA_DIRS"
mkdir -m700 "$out/smoke-home" "$out/smoke-runtime"
# Native Qt6 integration only; Qt5 desktop stays untouched.
# Plasma-NM core Wi-Fi/Ethernet and standard VPN support can be built without
# the optional OpenConnect WebEngine authentication plugin. Record this
# deliberate staged omission and rebuild OpenConnect when private QtWebEngine
# is available; no foreign Qt runtime is imported.
cat > "$out/device-build-scope.json" <<'JSON'
{"plasma_integration":"native Qt6 platform theme only; existing Qt5 untouched","powerdevil":"build genuine upstream helpers and policies in private staging. No privileged service activated or hardware settings changed in CI.","network":"core NM with standard VPN plugins, optional OpenConnect QtWebEngine authentication deferred until private QtWebEngine SDK; not full final NM feature coverage","display_audio":"real X11 display query and QML model/import tests, no Switch hardware writes or network connection attempts"}
JSON
for m in plasma-integration kscreen plasma-pa powerdevil plasma-nm;do
 b="$out/build-$m";d="$out/stage-$m";mkdir "$d"
 extra=()
 case "$m" in
  plasma-integration) extra=(-DBUILD_QT5=OFF -DBUILD_QT6=ON);;
  kscreen) extra=(-DWITH_X11=ON);;
  plasma-pa) extra=(-DBUILD_DOC=ON);;
  powerdevil) extra=(-DINSTALL_BROKEN_KAUTH_POLICY_FILES=ON);;
  plasma-nm) extra=(-DBUILD_OPENCONNECT=OFF);;
 esac
 cmake -S "$source/$m-6.6.7" -B "$b" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$device" \
  -DCMAKE_PREFIX_PATH="$device;$plasma;$extras;$helpers;$kf;$qt;$wl" -DCMAKE_INSTALL_RPATH="$device/lib;$plasma/lib;$extras/lib;$helpers/lib;$kf/lib;$qt/lib;$wl/lib" \
  -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF -DCMAKE_INSTALL_LIBDIR=lib \
  -DQT_MAJOR_VERSION=6 -DBUILD_TESTING=OFF -DBUILD_QCH=OFF -DKDE_INSTALL_USE_QT_SYS_PATHS=OFF \
  -DKDE_INSTALL_LIBDIR=lib -DKDE_INSTALL_QTPLUGINDIR=lib/qt6/plugins -DKDE_INSTALL_QMLDIR=lib/qt6/qml \
  -DKDE_INSTALL_SYSCONFDIR=etc -DKDE_INSTALL_AUTOSTARTDIR=etc/xdg/autostart -DKDE_INSTALL_DBUSDIR=share/dbus-1 -DKDE_INSTALL_DBUSSYSTEMSERVICEDIR=share/dbus-1/system-services -DKDE_INSTALL_SYSTEMDUSERUNITDIR=lib/systemd/user -DKDE_INSTALL_DBUSSERVICEDIR=share/dbus-1/services \
  "${extra[@]}" 2>&1 | tee "$out/$m-configure.log"
 grep -E "Qt6(Core)?_DIR:PATH=/opt/switch-plasma6/qt-6.10.3/" "$b/CMakeCache.txt"
 ! grep -E "Qt5(Core|Gui|Widgets)?_DIR:PATH=/" "$b/CMakeCache.txt"
 if [[ "$m" == powerdevil ]];then grep -E "LIBDDCUTIL_LIBRARY:FILEPATH=/usr/" "$b/CMakeCache.txt";fi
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
test -x "$device/bin/kscreen-console"
test -x "$device/lib/libexec/org_kde_powerdevil"
for h in chargethresholdhelper discretegpuhelper backlighthelper wakeupsourcehelper;do
 test -x "$device/lib/libexec/kf6/kauth/$h"
 test -f "$device/share/polkit-1/actions/org.kde.powerdevil.$h.policy"
 test -f "$device/share/dbus-1/system-services/org.kde.powerdevil.$h.service"
done
test -f "$device/lib/qt6/qml/org/kde/plasma/private/volume/qmldir"
test -f "$device/lib/qt6/qml/org/kde/plasma/networkmanagement/qmldir"
theme=$(find "$device/lib/qt6/plugins/platformthemes" -maxdepth 1 -type f -name '*KDEPlasmaPlatformTheme6*.so')
test -n "$theme"
set +x
mkdir "$out/smoke"
cat > "$out/smoke/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.27)
project(DeviceIntegrationSmoke LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 23)
find_package(Qt6 6.10.3 EXACT CONFIG REQUIRED COMPONENTS Core Gui Widgets Quick Qml QuickControls2)
add_executable(smoke smoke.cpp)
target_link_libraries(smoke PRIVATE Qt6::Widgets Qt6::Quick Qt6::Qml Qt6::QuickControls2)
CMAKE
cat > "$out/smoke/smoke.qml" <<'QML'
import QtQuick
import QtQuick.Controls
import org.kde.plasma.private.volume as Volume
import org.kde.plasma.networkmanagement as NM
import org.kde.quickcharts as Charts
import org.kde.prison as Prison
ApplicationWindow {
    width: 640
    height: 360
    visible: true
    Volume.PercentValidator { objectName: "audioValidator" }
    NM.NetworkModel { objectName: "networkModel" }
    Row {
        anchors.centerIn: parent
        spacing: 20
        Charts.LineChart {
            objectName: "chart"
            width: 280; height: 200
            valueSources: [Charts.ArraySource { array: [1, 5, 2, 7, 3] }]
            colorSource: Charts.ArraySource { array: ["red"] }
        }
        Prison.Barcode {
            objectName: "barcode"
            width: 200; height: 200
            content: "Switch Plasma Native"
            barcodeType: Prison.Barcode.QRCode
        }
    }
}
QML
cat > "$out/smoke/smoke.cpp" <<'CPP'
#include <QApplication>
#include <QQuickStyle>
#include <QQmlApplicationEngine>
#include <QQmlEngine>
#include <QQmlError>
#include <QQuickWindow>
#include <QPluginLoader>
#include <QTimer>
#include <QDebug>
#include <QImage>
int main(int argc,char **argv) {
 QApplication app(argc,argv);
 if(argc!=3 || QString::fromLatin1(qVersion())!="6.10.3")return 1;
 QPluginLoader plugin(QString::fromLocal8Bit(argv[2]));
 if(!plugin.instance()){qCritical()<<plugin.errorString();return 2;}
 qInfo()<<"Native KDE platform theme plugin:"<<plugin.instance()->metaObject()->className();
 QQmlApplicationEngine engine;
 QQuickStyle::setStyle("org.kde.breeze");
 bool error=false;
 QObject::connect(&engine,&QQmlEngine::warnings,&app,[&](const QList<QQmlError> &warnings){
   for (auto &w:warnings){qWarning()<<w.toString();if(w.description().contains("TypeError")||w.description().contains("ReferenceError"))error=true;}
 });
 engine.load(QUrl::fromLocalFile(QString::fromLocal8Bit(argv[1])));
 if(engine.rootObjects().size()!=1)return 3;
 auto *window=qobject_cast<QQuickWindow*>(engine.rootObjects().first());
 if(!window)return 4;
 for(auto *n:{"chart","barcode","audioValidator","networkModel"}) if(!window->findChild<QObject*>(n))return 5;
 QTimer::singleShot(1500,&app,[&]{
   auto im=window->grabWindow();
   auto *barcode=window->findChild<QObject*>("barcode");
   if(error||im.isNull()||im.size().width()<640||barcode->property("minimumWidth").toInt()<=0){qCritical()<<"render validation failed"<<error<<im.size()<<barcode->property("minimumWidth");app.exit(6);return;}
   im.save(QStringLiteral("device-integration-smoke.png"));
   qInfo()<<"Native X11 KDE platform theme, audio validator, NM model, QuickCharts and Prison barcode rendered";
   app.exit(0);
 });
 return app.exec();
}
CPP
cmake -S "$out/smoke" -B "$out/smoke-build" -G Ninja -DCMAKE_PREFIX_PATH="$device;$plasma;$extras;$helpers;$kf;$qt;$wl" -DCMAKE_BUILD_RPATH="$device/lib;$plasma/lib;$extras/lib;$helpers/lib;$kf/lib;$qt/lib;$wl/lib"
cmake --build "$out/smoke-build" --parallel 2
cat > "$out/device-smoke.sh" <<'SMOKE'
#!/usr/bin/env bash
set -euo pipefail
device=$1;out=$2;theme=$3
timeout 20 "$device/bin/kscreen-console" outputs | tee "$out/kscreen-outputs.log"
grep -F 'Screen:' "$out/kscreen-outputs.log";grep -E 'Connected:[[:space:]]+true' "$out/kscreen-outputs.log"
cd "$out"
QT_QPA_PLATFORMTHEME=kde "$out/smoke-build/smoke" "$out/smoke/smoke.qml" "$theme" 2>&1 | tee "$out/runtime-smoke.log"
test -s "$out/device-integration-smoke.png"
SMOKE
HOME="$out/smoke-home" XDG_CONFIG_HOME="$out/smoke-home/.config" XDG_CACHE_HOME="$out/smoke-home/.cache" XDG_RUNTIME_DIR="$out/smoke-runtime" XDG_CONFIG_DIRS="$device/etc/xdg:$plasma/etc/xdg:$kf/etc/xdg:/etc/xdg" XDG_MENU_PREFIX=plasma- XDG_CURRENT_DESKTOP=KDE XDG_SESSION_TYPE=x11 dbus-run-session -- xvfb-run -a -s '-screen 0 1280x720x24 +extension GLX +extension RANDR +extension COMPOSITE' env QT_QPA_PLATFORM=xcb LIBGL_ALWAYS_SOFTWARE=1 bash "$out/device-smoke.sh" "$device" "$out" "$theme"
python3 - "$base" "$prefix" "$out" <<'PYVERIFY'
import pathlib,sys,hashlib,re,subprocess,json,collections
base,prefix,out=map(pathlib.Path,sys.argv[1:]);base=base/prefix.relative_to('/')
def digest(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
gear=prefix/'plasma-device-6.6.7';pfx=str(prefix)
oldfiles={p.relative_to(base).as_posix():digest(p) for p in base.rglob('*') if p.is_file() and not p.is_symlink()}
oldlinks={p.relative_to(base).as_posix():str(p.readlink()) for p in base.rglob('*') if p.is_symlink()}
afterfiles={p.relative_to(prefix).as_posix():digest(p) for p in prefix.rglob('*') if p.is_file() and not p.is_symlink() and gear not in p.parents}
afterlinks={p.relative_to(prefix).as_posix():str(p.readlink()) for p in prefix.rglob('*') if p.is_symlink() and gear not in p.parents}
assert len(oldfiles)==50853 and len(oldlinks)==24936 and oldfiles==afterfiles and oldlinks==afterlinks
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
  for name,link in re.findall(r'(libQt6\S+|libKF6\S+|libKExiv2Qt6\S+|libPlasmaActivities\S+|libkonsole\S+|libkate\S+|libkerfuffle\S+|libpowerdevil\S+|libplasmanm\S+|libplasma-volume\S+|libQCoro6\S+|libKScreen\S+|libPlasma\S+|libLayerShellQt\S+)\s+=>\s+(\S+)',r):
   if name.startswith('libQt6'):expect=[pfx+'/qt-6.10.3/lib/']
   elif name.startswith(('libKF6BalooWidgets','libKF6KExiv2','libKExiv2Qt6','libkonsole','libkate','libkerfuffle')):expect=[pfx+'/plasma-device-6.6.7/lib/']
   elif name.startswith(('libpowerdevil','libplasmanm','libplasma-volume')):expect=[pfx+'/plasma-device-6.6.7/lib/']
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
assert elf>=15
(out/'base-receipt.log').write_text(f'Exact accepted Workspace input 46ff1cd7ecdadc01d2c2fae1c80f93299cf086e5f9239b7788cac8fedf30cfed; unchanged {len(oldfiles)} files, {len(oldlinks)} links. Device integration {len(actualfiles)} files, {len(actuallinks)} links, {elf} native ELF; separate per-source ownership manifests.\n')
print('Device integration files, links, ELF:',len(actualfiles),len(actuallinks),elf)
PYVERIFY
tar -C / -czf "$out/plasma-device-integration-payload.tar.gz" opt/switch-plasma6/plasma-device-6.6.7
cp "$source/VERIFIED-PLASMA-DEVICE-INTEGRATION-SOURCES.json" "$out/"
cp -a "$source/corresponding-source" "$out/"
cp "$source"/*-signature.log "$out/"
cp "$base/workspace-link-normalization.json" "$out/"
cp "$out/smoke/smoke.qml" "$out/device-smoke.qml"
cp "$out/smoke/smoke.cpp" "$out/device-smoke.cpp"
