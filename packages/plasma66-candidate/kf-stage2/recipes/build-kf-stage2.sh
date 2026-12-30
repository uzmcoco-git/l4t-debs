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
export PKG_CONFIG_PATH="$kf/lib/pkgconfig:$wl/lib/pkgconfig"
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
for m in bluez-qt kcalendarcore kdbusaddons kdnssd kwidgetsaddons kitemviews kitemmodels threadweaver kplotting;do
  b="$out/build-$m";d="$out/stage-$m";mkdir "$d"
  extra=()
  case "$m" in
    kwidgetsaddons) extra=(-DBUILD_PYTHON_BINDINGS=OFF);;
    kcalendarcore) extra=(-DUSE_QML=ON);;
    kdbusaddons) extra=(-DWITH_X11=ON);;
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
  merge_stage "$d$kf"
  rm -rf "$b" "$d"
done
mkdir "$out/smoke"
cat > "$out/smoke/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.27)
project(KFStage2Smoke LANGUAGES CXX)
find_package(Qt6 6.10.3 EXACT CONFIG REQUIRED COMPONENTS Core Widgets DBus)
find_package(ECM 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6BluezQt 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6CalendarCore 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6DBusAddons 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6DNSSD 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6WidgetsAddons 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6ItemViews 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6ItemModels 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6ThreadWeaver 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6Plotting 6.24.1 EXACT CONFIG REQUIRED)
add_executable(smoke smoke.cpp)
target_link_libraries(smoke PRIVATE Qt6::Core Qt6::Widgets Qt6::DBus KF6::BluezQt KF6::CalendarCore KF6::DBusAddons KF6::DNSSD KF6::WidgetsAddons KF6::ItemViews KF6::ItemModels KF6::ThreadWeaver KF6::Plotting)
CMAKE
cat > "$out/smoke/smoke.cpp" <<'CPP'
#include <QApplication>
#include <BluezQt/Manager>
#include <KCalendarCore/Event>
#include <KDBusService>
#include <KDNSSD/RemoteService>
#include <KMessageWidget>
#include <KCategorizedView>
#include <KSelectionProxyModel>
#include <ThreadWeaver/Queue>
#include <KPlotWidget>
#include <iostream>
int main(int argc,char **argv){
 QApplication app(argc,argv);
 app.setOrganizationDomain(QStringLiteral("example.invalid"));app.setApplicationName(QStringLiteral("kfstage2"));
 if(QString::fromLatin1(qVersion())!="6.10.3")return 1;
 BluezQt::Manager bluez;
 KCalendarCore::Event e;e.setSummary(QStringLiteral("native"));if(e.summary()!=QStringLiteral("native"))return 2;
 KDBusService dbus(KDBusService::Multiple);if(!dbus.isRegistered())return 3;
 KDNSSD::RemoteService mdns(QStringLiteral("native"),QStringLiteral("_http._tcp"),QStringLiteral("local"));if(mdns.serviceName()!=QStringLiteral("native"))return 4;
 KMessageWidget message(QStringLiteral("native"));if(message.text()!=QStringLiteral("native"))return 5;
 KCategorizedView view;KSelectionProxyModel proxy;KPlotWidget plot;ThreadWeaver::Queue queue;if(!queue.isEmpty())return 6;
 dbus.unregister();
 std::cout<<"KF6 6.24.1 stage2 native consumer smoke passed: nine modules with Qt 6.10.3\n";
 return 0;
}
CPP
cmake -S "$out/smoke" -B "$out/smoke-build" -G Ninja -DCMAKE_PREFIX_PATH="$kf;$qt;$wl"
cmake --build "$out/smoke-build" --parallel 2
QT_QPA_PLATFORM=offscreen dbus-run-session -- "$out/smoke-build/smoke" | tee "$out/runtime-smoke.log"
ldd "$out/smoke-build/smoke" | tee "$out/runtime-ldd.log"
! grep -F 'not found' "$out/runtime-ldd.log"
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
print('ARM64 ELFs per component prefix:',counts)
assert counts.get('kf6-6.24.1',0)>13 and sum(counts.values())>319
PY
tar -C / -czf "$out/kf-stage2-combined-payload.tar.gz" opt/switch-plasma6/qt-6.10.3 opt/switch-plasma6/wayland-1.26.0 opt/switch-plasma6/kf6-6.24.1
cp "$source/VERIFIED-KF-STAGE2-SOURCES.json" "$out/"
cp -a "$source/corresponding-source" "$out/"
