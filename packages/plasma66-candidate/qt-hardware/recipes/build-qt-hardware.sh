#!/usr/bin/env bash
set -euo pipefail
umask 022
[[ $(uname -m) == aarch64 && $(dpkg --print-architecture) == arm64 ]]
. /etc/os-release
[[ "$ID:$VERSION_CODENAME" == ubuntu:noble ]]
gcc -dumpfullversion | grep -E '^13\.'
getconf GNU_LIBC_VERSION | grep -Fx 'glibc 2.39'
base=$(realpath "$1");source=$(realpath "$2");out=$(realpath -m "$3")
[[ ! -e "$out" ]];mkdir "$out"
prefix=/opt/switch-plasma6;qt=$prefix/qt-6.10.3;wl=$prefix/wayland-1.26.0;kf=$prefix/kf6-6.24.1
test ! -e "$prefix";sudo install -d -m 0755 -o "$(id -u)" -g "$(id -g)" "$prefix"
cp -a "$base$qt" "$qt";cp -a "$base$wl" "$wl";cp -a "$base$kf" "$kf"
unset QT_PLUGIN_PATH QML2_IMPORT_PATH QML_IMPORT_PATH QT_QPA_PLATFORM LD_LIBRARY_PATH CMAKE_PREFIX_PATH LD_PRELOAD
export PATH="$qt/bin:$qt/libexec:$wl/bin:$PATH" PKG_CONFIG_PATH="$qt/lib/pkgconfig:$wl/lib/pkgconfig" CMAKE_PREFIX_PATH="$qt:$wl" CC=gcc CXX=g++ SOURCE_DATE_EPOCH=1798632000
"$qt/bin/qtpaths" --qt-version | grep -Fx 6.10.3
for m in qtserialport qtpositioning qtlocation qtsensors;do
 b="$out/build-$m";d="$out/stage-$m";mkdir "$d"
 "$qt/bin/qt-cmake" -S "$source/$m-everywhere-src-6.10.3" -B "$b" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$qt" -DCMAKE_PREFIX_PATH="$qt;$wl" -DQT_BUILD_TESTS=OFF -DQT_BUILD_EXAMPLES=OFF 2>&1 | tee "$out/$m-configure.log"
 cmake --build "$b" --parallel 2 2>&1 | tee "$out/$m-build.log"
 DESTDIR="$d" cmake --install "$b" 2>&1 | tee "$out/$m-install.log"
 python3 - "$d" "$qt" <<'PY'
import pathlib,hashlib,sys
root=pathlib.Path(sys.argv[1]);dst=pathlib.Path(sys.argv[2]);src=root/dst.relative_to('/')
assert src.is_dir()
for p in root.rglob('*'):
 if p.is_file() or p.is_symlink():assert src in p.parents,p
for p in src.rglob('*'):
 q=dst/p.relative_to(src)
 if not q.exists() and not q.is_symlink():continue
 if p.is_symlink():assert q.is_symlink() and p.readlink()==q.readlink(),q
 elif p.is_dir():assert q.is_dir() and not q.is_symlink(),q
 elif p.is_file():assert q.is_file() and not q.is_symlink() and hashlib.sha256(p.read_bytes()).digest()==hashlib.sha256(q.read_bytes()).digest(),q
 else:raise ValueError(p)
PY
 cp -a "$d$qt/." "$qt/";rm -rf "$b" "$d"
done
for m in SerialPort Positioning Location Sensors; do test -f "$qt/lib/cmake/Qt6$m/Qt6${m}Config.cmake";done
mkdir "$out/smoke"
cat > "$out/smoke/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.27)
project(QtHardwareSmoke LANGUAGES CXX)
find_package(Qt6 6.10.3 EXACT CONFIG REQUIRED COMPONENTS Core Gui Quick Qml SerialPort Positioning Location Sensors)
add_executable(smoke smoke.cpp)
target_link_libraries(smoke PRIVATE Qt6::Core Qt6::Gui Qt6::Quick Qt6::Qml Qt6::SerialPort Qt6::Positioning Qt6::Location Qt6::Sensors)
CMAKE
cat > "$out/smoke/smoke.cpp" <<'CPP'
#include <QGuiApplication>
#include <QSerialPort>
#include <QGeoCoordinate>
#include <QGeoServiceProvider>
#include <QSensor>
#include <QQmlEngine>
#include <QQmlComponent>
#include <QScopedPointer>
#include <iostream>
int main(int argc,char **argv) {
 QGuiApplication app(argc,argv);
 if(QString::fromLatin1(qVersion())!="6.10.3")return 1;
 QSerialPort port;if(port.isOpen())return 2;
 QGeoCoordinate c(40.0,30.0);if(!c.isValid())return 3;
 if(!QGeoServiceProvider::availableServiceProviders().contains(QStringLiteral("osm")))return 4;
 QSensor sensor("QAccelerometer");if(sensor.type()!="QAccelerometer")return 5;
 QQmlEngine e; QQmlComponent comp(&e);comp.setData("import QtQml\nimport QtPositioning\nQtObject { property var coordinate: QtPositioning.coordinate(40, 30) }",QUrl());
 QScopedPointer<QObject> obj(comp.create());if(!obj){std::cerr<<comp.errorString().toStdString();return 6;}
 std::cout<<"Qt 6.10.3 SerialPort, Positioning, Location OSM provider and Sensors native smoke passed (no devices or network used)\n";
}
CPP
"$qt/bin/qt-cmake" -S "$out/smoke" -B "$out/smoke-build" -G Ninja -DCMAKE_PREFIX_PATH="$qt;$wl" -DCMAKE_BUILD_RPATH="$qt/lib;$wl/lib"
cmake --build "$out/smoke-build" --parallel 2
ldd "$out/smoke-build/smoke" | tee "$out/runtime-ldd.log"
! grep -F 'not found' "$out/runtime-ldd.log"
awk -v prefix="$qt/lib/" '/libQt6.* =>/ {if (index($3,prefix)!=1) {print "Unexpected Qt library: "$0;bad=1}} END{exit bad}' "$out/runtime-ldd.log"
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software "$out/smoke-build/smoke" | tee "$out/runtime-smoke.log"
python3 - "$base" "$prefix" "$out" <<'PY'
import pathlib,sys,hashlib,re,subprocess
base,prefix,out=map(pathlib.Path,sys.argv[1:]);base=base/prefix.relative_to('/')
def digest(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
for p in base.rglob('*'):
 q=prefix/p.relative_to(base)
 if p.is_symlink():assert q.is_symlink() and p.readlink()==q.readlink()
 elif p.is_file():assert digest(p)==digest(q),p
counts={}
with (out/'payload.sha256').open('w') as f:
 for p in sorted(prefix.rglob('*')):
  if not p.is_file() or p.is_symlink():continue
  f.write(f'{digest(p)}  {p.relative_to("/")}\n')
  with p.open('rb') as q:
   if q.read(4)!=b'\x7fELF':continue
  assert 'AArch64' in subprocess.check_output(['readelf','-h',p],text=True),p
  v=subprocess.check_output(['readelf','--version-info',p],text=True)
  assert all(tuple(map(int,x))<=(2,39) for x in re.findall(r'GLIBC_(\d+)\.(\d+)',v)),p
  k=p.relative_to(prefix).parts[0];counts[k]=counts.get(k,0)+1
assert counts.get('kf6-6.24.1')==135 and counts.get('wayland-1.26.0')==5 and counts.get('qt-6.10.3')>301
print(counts)
PY
tar -C / -czf "$out/qt-hardware-combined-payload.tar.gz" opt/switch-plasma6/qt-6.10.3 opt/switch-plasma6/wayland-1.26.0 opt/switch-plasma6/kf6-6.24.1
cp "$source/VERIFIED-QT-HARDWARE-SOURCES.json" "$out/"
cp -a "$source/corresponding-source" "$out/"
