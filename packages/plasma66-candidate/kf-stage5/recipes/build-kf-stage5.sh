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
# Build the protocol XML and CMake metadata from independently authenticated sources.
d="$out/stage-protocols";mkdir "$d"
meson setup "$out/build-wayland-protocols" "$source/wayland-protocols-1.46" --prefix="$kf" --wrap-mode=nodownload -Dtests=false 2>&1 | tee "$out/wayland-protocols-configure.log"
meson compile -C "$out/build-wayland-protocols" 2>&1 | tee "$out/wayland-protocols-build.log"
DESTDIR="$d" meson install -C "$out/build-wayland-protocols" 2>&1 | tee "$out/wayland-protocols-install.log"
merge_stage "$d$kf";rm -rf "$d" "$out/build-wayland-protocols"
pkg-config --modversion wayland-protocols | grep -Fx 1.46
d="$out/stage-plasma-protocols";mkdir "$d"
cmake -S "$source/plasma-wayland-protocols-1.20.0" -B "$out/build-plasma-protocols" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$kf" -DCMAKE_PREFIX_PATH="$kf;$qt;$wl" -DBUILD_TESTING=OFF -DKDE_INSTALL_USE_QT_SYS_PATHS=OFF -DKDE_INSTALL_LIBDIR=lib 2>&1 | tee "$out/plasma-wayland-protocols-configure.log"
cmake --build "$out/build-plasma-protocols" --parallel 2 2>&1 | tee "$out/plasma-wayland-protocols-build.log"
DESTDIR="$d" cmake --install "$out/build-plasma-protocols" 2>&1 | tee "$out/plasma-wayland-protocols-install.log"
merge_stage "$d$kf";rm -rf "$d" "$out/build-plasma-protocols"
for m in kguiaddons kidletime kwindowsystem;do
  b="$out/build-$m";d="$out/stage-$m";mkdir "$d"
  case "$m" in
    kguiaddons) extra=(-DWITH_X11=ON -DWITH_WAYLAND=ON -DUSE_DBUS=ON -DBUILD_PYTHON_BINDINGS=OFF);;
    kidletime) extra=(-DWITH_X11=ON -DWITH_WAYLAND=ON);;
    kwindowsystem) extra=(-DKWINDOWSYSTEM_X11=ON -DKWINDOWSYSTEM_WAYLAND=ON -DKWINDOWSYSTEM_QML=ON);;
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
  merge_stage "$d$kf";rm -rf "$d" "$b"
done
mkdir "$out/smoke"
cat > "$out/smoke/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.27)
project(KFStage5Smoke LANGUAGES CXX)
find_package(Qt6 6.10.3 EXACT CONFIG REQUIRED COMPONENTS Core Gui)
find_package(ECM 6.24.1 EXACT CONFIG REQUIRED)
find_package(PlasmaWaylandProtocols 1.20.0 EXACT CONFIG REQUIRED)
find_package(KF6GuiAddons 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6IdleTime 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6WindowSystem 6.24.1 EXACT CONFIG REQUIRED)
add_executable(smoke smoke.cpp)
target_link_libraries(smoke PRIVATE Qt6::Core Qt6::Gui KF6::GuiAddons KF6::IdleTime KF6::WindowSystem)
CMAKE
cat > "$out/smoke/smoke.cpp" <<'CPP'
#include <QGuiApplication>
#include <QColor>
#include <KColorUtils>
#include <KIdleTime>
#include <KWindowSystem>
#include <iostream>
int main(int argc,char **argv){
 QGuiApplication app(argc,argv);
 if(QString::fromLatin1(qVersion())!="6.10.3")return 1;
 if(!KColorUtils::mix(QColor(Qt::black),QColor(Qt::white),0.5).isValid())return 2;
 if(!KWindowSystem::isPlatformX11() || KWindowSystem::isPlatformWayland())return 3;
 if(KIdleTime::instance()->idleTime()<0)return 4;
 std::cout<<"KF6 6.24.1 stage5 native X11 consumer smoke passed; Qt 6.10.3; three frameworks and protocol packages\n";
}
CPP
cmake -S "$out/smoke" -B "$out/smoke-build" -G Ninja -DCMAKE_PREFIX_PATH="$kf;$qt;$wl" -DCMAKE_BUILD_RPATH="$kf/lib;$qt/lib;$wl/lib"
cmake --build "$out/smoke-build" --parallel 2
export QT_PLUGIN_PATH="$kf/lib/qt6/plugins:$qt/plugins" QML2_IMPORT_PATH="$kf/lib/qt6/qml:$qt/qml"
ldd "$out/smoke-build/smoke" | tee "$out/runtime-ldd.log"
! grep -q 'not found' "$out/runtime-ldd.log"
dbus-run-session -- xvfb-run -a env QT_QPA_PLATFORM=xcb "$out/smoke-build/smoke" | tee "$out/runtime-smoke.log"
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
assert counts.get('kf6-6.24.1',0)>98 and sum(counts.values())>404
PYTHON
tar -C / -czf "$out/kf-stage5-combined-payload.tar.gz" opt/switch-plasma6/qt-6.10.3 opt/switch-plasma6/wayland-1.26.0 opt/switch-plasma6/kf6-6.24.1
cp "$source/VERIFIED-KF-STAGE5-SOURCES.json" "$out/"
cp -a "$source/corresponding-source" "$out/"
cp "$source/VERIFIED-PROTOCOL-SOURCES.json" "$out/"
