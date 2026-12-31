#!/usr/bin/env bash
# Native Ubuntu Noble ARM64 CI only; private SDK, no device deployment.
set -euo pipefail
umask 022
[[ $(uname -m) == aarch64 && $(dpkg --print-architecture) == arm64 ]]
. /etc/os-release
[[ "$ID:$VERSION_CODENAME" == ubuntu:noble ]]
gcc -dumpfullversion | grep -E '^13\.'
getconf GNU_LIBC_VERSION | grep -Fx 'glibc 2.39'
base=$(realpath "$1");source=$(realpath "$2");out=$(realpath -m "$3")
[[ ! -e "$out" ]];mkdir "$out"
prefix=/opt/switch-plasma6
qt=$prefix/qt-6.10.3;wl=$prefix/wayland-1.26.0;kf=$prefix/kf6-6.24.1
test ! -e "$prefix"
sudo install -d -m 0755 -o "$(id -u)" -g "$(id -g)" "$prefix"
cp -a "$base$qt" "$qt";cp -a "$base$wl" "$wl";cp -a "$base$kf" "$kf"
unset QT_PLUGIN_PATH QML2_IMPORT_PATH QML_IMPORT_PATH QT_QPA_PLATFORM LD_LIBRARY_PATH CMAKE_PREFIX_PATH LD_PRELOAD
export PATH="$kf/bin:$qt/bin:$qt/libexec:$wl/bin:$PATH"
export PKG_CONFIG_PATH="$kf/share/pkgconfig:$kf/lib/pkgconfig:$wl/lib/pkgconfig"
export CMAKE_PREFIX_PATH="$kf:$qt:$wl" CC=gcc CXX=g++ SOURCE_DATE_EPOCH=1798632000
"$qt/bin/qtpaths" --qt-version | grep -Fx 6.10.3
pkg-config --modversion wayland-client | grep -Fx 1.26.0
merge_stage() {
 python3 - "$1" "$kf" <<'PY'
import hashlib,pathlib,sys
src,dst=map(pathlib.Path,sys.argv[1:])
for p in src.rglob('*'):
 q=dst/p.relative_to(src)
 if not q.exists() and not q.is_symlink():continue
 if p.is_symlink():assert q.is_symlink() and p.readlink()==q.readlink(),q
 elif p.is_dir():assert q.is_dir() and not q.is_symlink(),q
 elif p.is_file():assert q.is_file() and not q.is_symlink() and hashlib.sha256(p.read_bytes()).digest()==hashlib.sha256(q.read_bytes()).digest(),q
 else:raise ValueError(p)
PY
 cp -a "$1/." "$kf/"
}
for m in kcolorscheme kcrash kdeclarative kdesu kpackage kservice krunner kstatusnotifieritem ktextwidgets knotifications kpeople;do
  b="$out/build-$m";d="$out/stage-$m";mkdir "$d";extra=()
  case "$m" in
    kcrash) extra=(-DWITH_X11=ON);;
    kdeclarative) extra=(-DBUILD_EXAMPLES=OFF);;
    kpackage) extra=(-DUSE_DBUS=ON);;
    kstatusnotifieritem) extra=(-DUSE_DBUS=ON -DBUILD_PYTHON_BINDINGS=OFF -DWITHOUT_X11=OFF);;
    ktextwidgets) extra=(-DWITH_TEXT_TO_SPEECH=ON);;
    knotifications) extra=(-DUSE_DBUS=ON -DBUILD_PYTHON_BINDINGS=OFF);;
    kpeople) extra=(-DUSE_DBUS=ON -DENABLE_EXAMPLES=OFF);;
  esac
  cmake -S "$source/$m-6.24.1" -B "$b" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$kf" -DCMAKE_PREFIX_PATH="$kf;$qt;$wl" \
    -DQT_MAJOR_VERSION=6 -DBUILD_TESTING=OFF -DBUILD_QCH=OFF -DKDE_INSTALL_USE_QT_SYS_PATHS=OFF \
    -DKDE_INSTALL_LIBDIR=lib -DKDE_INSTALL_QTPLUGINDIR=lib/qt6/plugins -DKDE_INSTALL_QMLDIR=lib/qt6/qml \
    -DCMAKE_INSTALL_RPATH="$kf/lib;$qt/lib;$wl/lib" -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF "${extra[@]}" \
    2>&1 | tee "$out/$m-configure.log"
  cmake --build "$b" --parallel 2 2>&1 | tee "$out/$m-build.log"
  DESTDIR="$d" cmake --install "$b" 2>&1 | tee "$out/$m-install.log"
  test -d "$d$kf"
  merge_stage "$d$kf";rm -rf "$b" "$d"
done
mkdir "$out/smoke"
cat > "$out/smoke/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.27)
project(KFStage6Smoke LANGUAGES CXX)
find_package(Qt6 6.10.3 EXACT CONFIG REQUIRED COMPONENTS Core Gui Widgets Qml Quick)
find_package(KF6ColorScheme 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6Crash 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6Declarative 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6Su 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6Package 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6Service 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6Runner 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6StatusNotifierItem 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6TextWidgets 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6Notifications 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6People 6.24.1 EXACT CONFIG REQUIRED)
add_executable(smoke smoke.cpp)
target_link_libraries(smoke PRIVATE Qt6::Core Qt6::Gui Qt6::Widgets Qt6::Qml Qt6::Quick KF6::ColorScheme KF6::Crash KF6::CalendarEvents KF6::Su KF6::Package KF6::Service KF6::Runner KF6::StatusNotifierItem KF6::TextWidgets KF6::Notifications KF6::People)
CMAKE
cat > "$out/smoke/smoke.cpp" <<'CPP'
#include <QApplication>
#include <QQmlEngine>
#include <QQmlComponent>
#include <QScopedPointer>
#include <KColorScheme>
#include <KCrash>
#include <KDESu/StubProcess>
#include <KPackage/Package>
#include <KService>
#include <KRunner/QueryMatch>
#include <KStatusNotifierItem>
#include <KTextEdit>
#include <KNotification>
#include <KPeople/PersonsModel>
#include <iostream>
int main(int argc,char **argv) {
 QApplication app(argc,argv);
 if(QString::fromLatin1(qVersion())!="6.10.3")return 1;
 if(!KColorScheme().foreground().color().isValid())return 2;
 KCrash::initialize();
 KDESu::StubProcess p; // no command execution
 KPackage::Package pkg;
 if(pkg.isValid())return 3;
 KService service(QStringLiteral("test"),QStringLiteral("/bin/true"),QStringLiteral("system-run"));
 if(service.name()!="test")return 4;
 KRunner::QueryMatch match; match.setText(QStringLiteral("test"));
 if(match.text()!="test")return 5;
 KStatusNotifierItem item; item.setTitle(QStringLiteral("test"));
 if(item.title()!="test")return 6;
 KTextEdit edit(QStringLiteral("test"));if(edit.toPlainText()!="test")return 7;
 KNotification note(QStringLiteral("test"));if(note.eventId()!="test")return 8;
 KPeople::PersonsModel people;
 QQmlEngine engine;
 QQmlComponent qml(&engine);
 qml.setData("import QtQuick\nimport org.kde.kquickcontrolsaddons 2.0\nItem {}",QUrl());
 QScopedPointer<QObject> obj(qml.create());if(!obj){std::cerr<<qml.errorString().toStdString();return 9;}
 std::cout<<"KF6 6.24.1 stage6 native consumer smoke passed; Qt 6.10.3; eleven frameworks\n";
}
CPP
cmake -S "$out/smoke" -B "$out/smoke-build" -G Ninja -DCMAKE_PREFIX_PATH="$kf;$qt;$wl" -DCMAKE_BUILD_RPATH="$kf/lib;$qt/lib;$wl/lib"
cmake --build "$out/smoke-build" --parallel 2
export QT_PLUGIN_PATH="$kf/lib/qt6/plugins:$qt/plugins" QML2_IMPORT_PATH="$kf/lib/qt6/qml:$qt/qml" XDG_DATA_DIRS="$kf/share:/usr/share"
ldd "$out/smoke-build/smoke" | tee "$out/runtime-ldd.log"
! grep -q 'not found' "$out/runtime-ldd.log"
mkdir -m700 "$out/smoke-home" "$out/smoke-runtime"
HOME="$out/smoke-home" XDG_RUNTIME_DIR="$out/smoke-runtime" dbus-run-session -- xvfb-run -a env QT_QPA_PLATFORM=xcb QT_QUICK_BACKEND=software "$out/smoke-build/smoke" | tee "$out/runtime-smoke.log"
python3 - "$base" "$prefix" "$out" <<'PYTHON'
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
print('ARM64 ELFs per component prefix:',counts)
assert counts.get('kf6-6.24.1',0)>108 and sum(counts.values())>414
PYTHON
tar -C / -czf "$out/kf-stage6-combined-payload.tar.gz" opt/switch-plasma6/qt-6.10.3 opt/switch-plasma6/wayland-1.26.0 opt/switch-plasma6/kf6-6.24.1
cp "$source/VERIFIED-KF-STAGE6-SOURCES.json" "$out/"
cp -a "$source/corresponding-source" "$out/"
