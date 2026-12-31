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
for m in libplasma kpipewire kactivitymanagerd kglobalacceld polkit-kde-agent-1 breeze qqc2-breeze-style;do
 b="$out/build-$m";d="$out/stage-$m";mkdir "$d"
 extra=()
 case "$m" in
  libplasma) extra=(-DWITHOUT_X11=OFF);;
  kglobalacceld) extra=(-DWITH_X11=ON);;
  breeze) extra=(-DBUILD_QT5=OFF -DBUILD_QT6=ON -DWITH_DECORATIONS=ON -DWITH_WALLPAPERS=ON);;
  qqc2-breeze-style) extra=(-DUSE_DBUS=ON);;
 esac
 cmake -S "$source/$m-6.6.7" -B "$b" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$plasma" \
  -DCMAKE_PREFIX_PATH="$plasma;$helpers;$kf;$qt;$wl" -DCMAKE_INSTALL_RPATH="$plasma/lib;$helpers/lib;$kf/lib;$qt/lib;$wl/lib" \
  -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF -DCMAKE_INSTALL_LIBDIR=lib \
  -DQT_MAJOR_VERSION=6 -DBUILD_TESTING=OFF -DBUILD_QCH=OFF -DKDE_INSTALL_USE_QT_SYS_PATHS=OFF \
  -DKDE_INSTALL_LIBDIR=lib -DKDE_INSTALL_QTPLUGINDIR=lib/qt6/plugins -DKDE_INSTALL_QMLDIR=lib/qt6/qml \
  -DKDE_INSTALL_SYSCONFDIR=etc -DKDE_INSTALL_AUTOSTARTDIR=etc/xdg/autostart -DKDE_INSTALL_SYSTEMDUSERUNITDIR=lib/systemd/user -DKDE_INSTALL_DBUSSERVICEDIR=share/dbus-1/services \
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
# Runtime verification is isolated: no live polkit, activity or shortcut services.
find "$plasma" -type f \( -iname '*breeze*.so' -o -iname '*kpipewire*.so*' -o -iname '*plasma*.so*' -o -name kactivitymanagerd -o -name kglobalacceld -o -name polkit-kde-authentication-agent-1 \) | tee "$out/stage2-components.log"
for p in libPlasma libPlasmaQuick libKPipeWire kactivitymanagerd kglobalacceld polkit-kde-authentication-agent-1 breeze; do
 grep -i "$p" "$out/stage2-components.log" >/dev/null
done
find "$plasma/lib/qt6/qml" -name qmldir | grep -i breeze | tee "$out/breeze-qml.log"
test -s "$out/breeze-qml.log"
mkdir "$out/smoke"
cat > "$out/smoke/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.27)
project(PlasmaStage2Smoke LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
find_package(Qt6 6.10.3 EXACT CONFIG REQUIRED COMPONENTS Core Gui Widgets Quick Qml QuickControls2)
find_package(Plasma 6.6.7 EXACT CONFIG REQUIRED)
find_package(PlasmaQuick 6.6.7 EXACT CONFIG REQUIRED)
find_package(KGlobalAccelD 6.6.7 EXACT CONFIG REQUIRED)
find_package(Breeze 6.6.7 EXACT CONFIG REQUIRED)
find_package(QQC2BreezeStyle 6.6.7 EXACT CONFIG REQUIRED)
add_executable(smoke smoke.cpp)
target_link_libraries(smoke PRIVATE Qt6::Core Qt6::Gui Qt6::Widgets Qt6::Quick Qt6::Qml Qt6::QuickControls2)
CMAKE
cat > "$out/smoke/smoke.cpp" <<'CPP'
#include <QApplication>
#include <QStyleFactory>
#include <QStyle>
#include <QQuickStyle>
#include <QQmlEngine>
#include <QQmlComponent>
#include <QDebug>
#include <QLibrary>
#include <QFileInfo>
#include <memory>
int main(int argc,char **argv){
 QApplication app(argc,argv);
 if(QString::fromLatin1(qVersion())!="6.10.3")return 1;
 std::unique_ptr<QStyle> style(QStyleFactory::create("Breeze"));
 if(!style){qCritical()<<QStyleFactory::keys();return 2;}
 QLibrary plasma("/opt/switch-plasma6/plasma-6.6.7/lib/libPlasma.so");
 if(!plasma.load()){qCritical()<<plasma.errorString();return 3;}
 QLibrary pipewire("/opt/switch-plasma6/plasma-6.6.7/lib/libKPipeWire.so");
 if(!pipewire.load()){qCritical()<<pipewire.errorString();return 4;}
 if(argc!=2)return 5;
 QQuickStyle::setStyle(QString::fromLocal8Bit(argv[1]));
 QQmlEngine engine;
 QQmlComponent c(&engine);
 c.setData("import QtQuick\nimport QtQuick.Controls\nButton { text: \"Switch Plasma\" }",QUrl());
 std::unique_ptr<QObject> button(c.create());
 if(!button){qCritical()<<c.errors();return 6;}
 if(QQuickStyle::name()!=QString::fromLocal8Bit(argv[1])){qCritical()<<QQuickStyle::name();return 7;}
 qInfo()<<"Plasma 6.6.7 native Breeze widget and QML Button plus libPlasma and KPipeWire loaded; Qt 6.10.3";
}
CPP
cmake -S "$out/smoke" -B "$out/smoke-build" -G Ninja -DCMAKE_PREFIX_PATH="$plasma;$helpers;$kf;$qt;$wl" -DCMAKE_BUILD_RPATH="$plasma/lib;$helpers/lib;$kf/lib;$qt/lib;$wl/lib"
cmake --build "$out/smoke-build" --parallel 2
export QT_PLUGIN_PATH="$plasma/lib/qt6/plugins:$helpers/lib/qt6/plugins:$kf/lib/qt6/plugins:$qt/plugins" QML2_IMPORT_PATH="$plasma/lib/qt6/qml:$helpers/lib/qt6/qml:$kf/lib/qt6/qml:$qt/qml" QML_IMPORT_PATH="$plasma/lib/qt6/qml:$helpers/lib/qt6/qml:$kf/lib/qt6/qml:$qt/qml" XDG_DATA_DIRS="$plasma/share:$helpers/share:$kf/share:/usr/share"
ldd "$out/smoke-build/smoke" | tee "$out/runtime-ldd.log"
mkdir -m700 "$out/smoke-home" "$out/smoke-runtime"
# Use the installed actual Breeze QML module, not the Qt fallback style.
stylemodule=$(while IFS= read -r f; do if grep -qE '^Button[[:space:]]' "$f"; then sed -n 's/^module //p' "$f";fi;done < "$out/breeze-qml.log")
test -n "$stylemodule";test "$(printf '%s\n' "$stylemodule" | wc -l)" -eq 1
HOME="$out/smoke-home" XDG_RUNTIME_DIR="$out/smoke-runtime" dbus-run-session -- xvfb-run -a env QT_QPA_PLATFORM=xcb QT_QUICK_BACKEND=software "$out/smoke-build/smoke" "$stylemodule" 2>&1 | tee "$out/runtime-smoke.log"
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
  for name,link in re.findall(r'(libQt6\S+|libKF6\S+|libKDecoration3\S+|libPlasmaActivities\S+|libKWayland\S+|libLayerShellQt\S+|libKScreen\S+|libKNightTime\S+|libPlasma\S+|libKPipeWire\S+|libKGlobalAccelD\S+|libbreeze\S+|libdisplay-info\S+|libKirigamiAddons\S+|libpolkit-qt6\S+)\s+=>\s+(\S+)',r):
   if name.startswith('libQt6'):expect=[pfx+'/qt-6.10.3/lib/']
   elif name.startswith(('libKF6PulseAudioQt','libdisplay-info','libKirigamiAddons')):expect=[pfx+'/plasma-helpers-6.6.7/lib/']
   elif name.startswith('libKF6') and not name.startswith('libKF6Screen') or name.startswith('libpolkit-qt6'):expect=[pfx+'/kf6-6.24.1/lib/']
   else:expect=[pfx+'/plasma-6.6.7/lib/']
   assert any(link.startswith(x) for x in expect),(p,name,link)
print('ARM64 ELFs per component prefix:',counts)
assert counts.get('qt-6.10.3')==317 and counts.get('wayland-1.26.0')==5 and counts.get('kf6-6.24.1')==320 and counts.get('plasma-6.6.7',0)>19 and counts.get('plasma-helpers-6.6.7')==20
PY
tar -C / -czf "$out/plasma-stage2-combined-payload.tar.gz" opt/switch-plasma6/qt-6.10.3 opt/switch-plasma6/wayland-1.26.0 opt/switch-plasma6/kf6-6.24.1 opt/switch-plasma6/plasma-6.6.7 opt/switch-plasma6/plasma-helpers-6.6.7
cp "$source/VERIFIED-PLASMA-STAGE2-SOURCES.json" "$out/"
cp -a "$source/corresponding-source" "$out/"
cp "$source"/*-signature.log "$out/"
cp "$(dirname "$base")/combined-input-receipt.json" "$out/"
