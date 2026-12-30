#!/usr/bin/env bash
# Native runner ONLY; do not execute on user's Switch.
set -euo pipefail
umask 022
[[ $# = 3 ]] || { echo 'Usage: build-qtextra.sh VERIFIED_BASE_DIR VERIFIED_SOURCE_DIR NEW_OUTPUT'; exit 2; }
[[ $(uname -m) = aarch64 && $(dpkg --print-architecture) = arm64 ]]
. /etc/os-release
[[ "$ID:$VERSION_CODENAME" = ubuntu:noble ]]
gcc -dumpfullversion | grep -Eq '^13\.'
getconf GNU_LIBC_VERSION | grep -Fx 'glibc 2.39'
base=$(realpath "$1"); sources=$(realpath "$2"); out=$(realpath -m "$3")
[[ ! -e "$out" ]]; mkdir "$out"
[[ $(df -Pk "$out" | awk 'END{print $4}') -ge 7340032 ]]
prefix=/opt/switch-plasma6/qt-6.10.3
wlprefix=/opt/switch-plasma6/wayland-1.26.0
test -f "$base$prefix/lib/cmake/Qt6/Qt6Config.cmake"
test -f "$sources/VERIFIED-EXTRA-SOURCES.json"
test ! -e /opt/switch-plasma6
sudo install -d -m 0755 -o "$(id -u)" -g "$(id -g)" /opt/switch-plasma6
cp -a "$base$prefix" "$prefix"
cp -a "$base$wlprefix" "$wlprefix"
unset QT_PLUGIN_PATH QML2_IMPORT_PATH QML_IMPORT_PATH QT_QPA_PLATFORM LD_LIBRARY_PATH CMAKE_PREFIX_PATH LD_PRELOAD
export PATH="$prefix/bin:$prefix/libexec:$wlprefix/bin:$PATH"
export PKG_CONFIG_PATH="$wlprefix/lib/pkgconfig"
pkg-config --modversion wayland-client | grep -Fx 1.26.0
export CC=gcc CXX=g++ SOURCE_DATE_EPOCH=1798632000
export CMAKE_PREFIX_PATH="$prefix:$wlprefix"
"$prefix/bin/qtpaths" --qt-version | grep -Fx 6.10.3
# Every module installs into an empty DESTDIR first. Allow identical shared
# files but reject differing collisions, preserving verified Qtbase.
merge_stage() {
 python3 - "$1" "$prefix" <<'PY'
import hashlib,pathlib,sys
src=pathlib.Path(sys.argv[1]); dst=pathlib.Path(sys.argv[2])
for p in src.rglob('*'):
 q=dst/p.relative_to(src)
 if not q.exists() and not q.is_symlink():continue
 if p.is_symlink():
  assert q.is_symlink() and p.readlink()==q.readlink(),f'Conflict {q}'
 elif p.is_dir():
  assert q.is_dir() and not q.is_symlink(),f'Conflict {q}'
 elif p.is_file():
  assert q.is_file() and not q.is_symlink() and hashlib.sha256(p.read_bytes()).digest()==hashlib.sha256(q.read_bytes()).digest(),f'Conflict {q}'
 else: raise SystemExit(f'Unexpected staged file {p}')
PY
 cp -a "$1/." "$prefix/"
}
for m in qtmultimedia qtconnectivity qtspeech qtvirtualkeyboard qtcharts; do
  build="$out/build-$m"; stage="$out/stage-$m"
  mkdir "$stage"
  extra=()
  case "$m" in
    qtmultimedia) extra=(-DFEATURE_ffmpeg=ON -DFEATURE_gstreamer=ON);;
    qtvirtualkeyboard) extra=(-DFEATURE_vkb_sensitive_debug=OFF);;
  esac
  "$prefix/bin/qt-cmake" -S "$sources/$m-everywhere-src-6.10.3" -B "$build" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$prefix" -DCMAKE_PREFIX_PATH="$prefix;$wlprefix" \
    -DQT_BUILD_TESTS=OFF -DQT_BUILD_EXAMPLES=OFF "${extra[@]}" \
    2>&1 | tee "$out/$m-configure.log"
  cmake --build "$build" --parallel 2 2>&1 | tee "$out/$m-build.log"
  DESTDIR="$stage" cmake --install "$build" 2>&1 | tee "$out/$m-install.log"
  test -d "$stage$prefix"
  merge_stage "$stage$prefix"
  case "$m" in
   qtmultimedia) test -f "$prefix/lib/cmake/Qt6Multimedia/Qt6MultimediaConfig.cmake"; test -f "$prefix/plugins/multimedia/libffmpegmediaplugin.so";;
   qtconnectivity) test -f "$prefix/lib/cmake/Qt6Bluetooth/Qt6BluetoothConfig.cmake"; test -f "$prefix/lib/cmake/Qt6Nfc/Qt6NfcConfig.cmake";;
   qtspeech) test -f "$prefix/lib/cmake/Qt6TextToSpeech/Qt6TextToSpeechConfig.cmake";;
   qtvirtualkeyboard) test -f "$prefix/lib/cmake/Qt6VirtualKeyboard/Qt6VirtualKeyboardConfig.cmake";;
   qtcharts) test -f "$prefix/lib/cmake/Qt6Charts/Qt6ChartsConfig.cmake";;
  esac
  # Free build tree only after verified install to isolated prefix.
  rm -rf "$build" "$stage"
done
# Real shader compilation (no GPU claim).
cat > "$out/smoke.vert" <<'GLSL'
#version 440
layout(location = 0) in vec4 position;
void main() { gl_Position = position; }
GLSL
qsb --glsl "100 es,120,150" -o "$out/smoke.qsb" "$out/smoke.vert" 2>&1 | tee "$out/shader-smoke.log"
test -s "$out/smoke.qsb"
# Verify native C++ QtSvg rendering and QML/Quick component creation with pinned CMake package.
mkdir "$out/smoke"
cat > "$out/smoke/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.22)
project(QtModuleSmoke LANGUAGES CXX)
find_package(Qt6 6.10.3 EXACT CONFIG REQUIRED COMPONENTS Core Gui Qml Quick Svg Core5Compat WaylandClient WaylandCompositor Multimedia Bluetooth Nfc TextToSpeech VirtualKeyboard Charts)
add_executable(smoke smoke.cpp)
target_link_libraries(smoke PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::Svg Qt6::Core5Compat Qt6::WaylandClient Qt6::WaylandCompositor Qt6::Multimedia Qt6::Bluetooth Qt6::Nfc Qt6::TextToSpeech Qt6::VirtualKeyboard Qt6::Charts)
CMAKE
cat > "$out/smoke/smoke.cpp" <<'CPP'
#include <QGuiApplication>
#include <QTextCodec>
#include <QImageReader>
#include <QTranslator>
#include <QMediaFormat>
#include <QBluetoothUuid>
#include <QTextToSpeech>
#include <QtCharts/QLineSeries>
#include <QQmlEngine>
#include <QQmlComponent>
#include <QQuickItem>
#include <QSvgRenderer>
#include <QImage>
#include <QPainter>
#include <memory>
#include <iostream>
int main(int argc,char **argv) {
 QGuiApplication a(argc, argv);
 if (QString::fromLatin1(qVersion()) != "6.10.3") return 1;
 auto *codec=QTextCodec::codecForName("UTF-8");
 if(!codec || codec->toUnicode("hello")!=QStringLiteral("hello")) return 5;
 if(!QImageReader::supportedImageFormats().contains("webp") || !QImageReader::supportedImageFormats().contains("tiff")) return 6;
 QMediaFormat fmt;
 if(QBluetoothUuid(QBluetoothUuid::ServiceClassUuid::SerialPort).isNull()) return 8;
 QLineSeries series; series.append(0,0);series.append(1,1);if(series.count()!=2)return 9;
 if(QTextToSpeech::availableEngines().isEmpty())return 10;
 QTranslator tr;
 if(!tr.load(QStringLiteral("/opt/switch-plasma6/qt-6.10.3/translations/qtbase_tr.qm"))) return 7;
 QSvgRenderer svg(QByteArray("<svg xmlns='http://www.w3.org/2000/svg' width='16' height='16'><rect width='16' height='16' fill='#ff0000'/></svg>"));
 if (!svg.isValid()) return 2;
 QImage im(16,16,QImage::Format_ARGB32); im.fill(Qt::transparent);
 QPainter p(&im);svg.render(&p);p.end();
 if(im.pixelColor(8,8)!=QColor(Qt::red)) return 3;
 QQmlEngine engine;
 QQmlComponent component(&engine);
 component.setData("import QtQuick\nRectangle { width: 16; height: 16; color: 'red'; property int result: 6 * 7 }", QUrl());
 std::unique_ptr<QObject> obj(component.create());
 if(!obj || !qobject_cast<QQuickItem*>(obj.get()) || obj->property("result").toInt()!=42){std::cerr<<component.errorString().toStdString();return 4;}
 std::cout<<"Qt 6.10.3 SVG, QML, Core5Compat, WebP/TIFF, translations, Multimedia, Bluetooth, Speech and Charts passed\n";
 return 0;
}
CPP
"$prefix/bin/qt-cmake" -S "$out/smoke" -B "$out/smoke-build" -G Ninja -DCMAKE_PREFIX_PATH="$prefix;$wlprefix"
cmake --build "$out/smoke-build" --parallel 2
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software "$out/smoke-build/smoke" 2>&1 | tee "$out/runtime-smoke.log"
ldd "$out/smoke-build/smoke" | tee "$out/runtime-ldd.log"
! grep -F 'not found' "$out/runtime-ldd.log"
python3 - "$prefix" "$out" "$base" <<'PY'
import pathlib,sys,hashlib,re,subprocess
prefix=pathlib.Path(sys.argv[1]);out=pathlib.Path(sys.argv[2]);base=pathlib.Path(sys.argv[3])/prefix.parent.relative_to('/')
for f in base.rglob('*'):
 if f.is_file() and not f.is_symlink():
  assert hashlib.sha256(f.read_bytes()).digest()==hashlib.sha256((prefix.parent/f.relative_to(base)).read_bytes()).digest(),f
count=0
with (out/'payload.sha256').open('w') as receipt:
 for p in sorted(prefix.parent.rglob('*')):
  if p.is_symlink() or not p.is_file():continue
  with p.open('rb') as f:
   magic=f.read(4);f.seek(0);h=hashlib.file_digest(f,'sha256').hexdigest()
  receipt.write(f'{h}  {p.relative_to(prefix.parent.parent.parent)}\n')
  if magic!=b'\x7fELF':continue
  assert 'AArch64' in subprocess.check_output(['readelf','-h',p],text=True),p
  v=subprocess.run(['readelf','--version-info',p],capture_output=True,check=True,text=True).stdout
  assert all(tuple(map(int,x))<=(2,39) for x in re.findall(r'GLIBC_(\d+)\.(\d+)',v)),p
  count+=1
assert count>0
print('Native ARM64 ELF files:',count)
PY
tar -C / -czf "$out/qtextra-combined-payload.tar.gz" opt/switch-plasma6/qt-6.10.3 opt/switch-plasma6/wayland-1.26.0
cp "$sources/VERIFIED-EXTRA-SOURCES.json" "$out/"
cp -a "$sources/source" "$out/corresponding-source"
echo 'Review candidate only: Qt coherent SDK + Multimedia, Connectivity, Speech, VirtualKeyboard and Charts. No DEB or Switch GPU validation.'
