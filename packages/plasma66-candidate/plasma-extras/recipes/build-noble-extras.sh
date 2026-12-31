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
# Qt 6.10 requires explicit discovery of private module CMake targets.
# Preserve QCoro QML support and the upstream private-header link.
python3 - "$source" "$out" <<'PATCH'
import pathlib,sys,difflib
source,out=map(pathlib.Path,sys.argv[1:])
p=source/'qcoro/qcoro/qml/CMakeLists.txt'
old=p.read_text()
assert old.count('Qt::QmlPrivate')==1
new='find_package(Qt6 6.10.3 EXACT CONFIG REQUIRED COMPONENTS QmlPrivate)\n'+old.replace('Qt::QmlPrivate','Qt6::QmlPrivate')
p.write_text(new)
(out/'extras-patches.log').write_text(''.join(difflib.unified_diff(old.splitlines(True),new.splitlines(True),fromfile=str(p.relative_to(source)),tofile=str(p.relative_to(source)))))
PATCH
extras=$prefix/plasma-extras-6.6.7;mkdir "$extras"
export PATH="$extras/bin:$PATH" PKG_CONFIG_PATH="$extras/lib/pkgconfig:$extras/share/pkgconfig:$PKG_CONFIG_PATH" CMAKE_PREFIX_PATH="$extras:$CMAKE_PREFIX_PATH"
for m in qcoro libqaccessibilityclient;do
 b="$out/build-$m";d="$out/stage-$m";mkdir "$d"
 extra=()
 if [[ "$m" == qcoro ]];then
   # Plasma Core/DBus/Network and existing Qt Quick/QML supported. Private Qt
   # WebSockets has not yet been built; revisit this optional module if needed.
   extra=(-DBUILD_SHARED_LIBS=ON -DUSE_QT_VERSION=6 -DQCORO_WITH_QTDBUS=ON -DQCORO_WITH_QTNETWORK=ON -DQCORO_WITH_QTWEBSOCKETS=OFF -DQCORO_WITH_QTQUICK=ON -DQCORO_WITH_QML=ON -DQCORO_WITH_QTTEST=ON -DQCORO_BUILD_EXAMPLES=OFF)
 fi
 cmake -S "$source/$m" -B "$b" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$extras" \
  -DCMAKE_PREFIX_PATH="$extras;$plasma;$helpers;$kf;$qt;$wl" -DCMAKE_INSTALL_RPATH="$extras/lib;$plasma/lib;$helpers/lib;$kf/lib;$qt/lib;$wl/lib" \
  -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF -DCMAKE_INSTALL_LIBDIR=lib -DQT_MAJOR_VERSION=6 -DBUILD_TESTING=OFF \
  -DKDE_INSTALL_USE_QT_SYS_PATHS=OFF -DKDE_INSTALL_LIBDIR=lib -DKDE_INSTALL_QTPLUGINDIR=lib/qt6/plugins -DKDE_INSTALL_QMLDIR=lib/qt6/qml \
  "${extra[@]}" 2>&1 | tee "$out/$m-configure.log"
 cmake --build "$b" --parallel 2 2>&1 | tee "$out/$m-build.log"
 DESTDIR="$d" cmake --install "$b" 2>&1 | tee "$out/$m-install.log"
 python3 - "$d" "$extras" <<'PYINSTALL'
import hashlib,pathlib,sys
stage,extras=map(pathlib.Path,sys.argv[1:]);src=stage/extras.relative_to('/')
assert src.is_dir()
for p in stage.rglob('*'):
 if p.is_file() or p.is_symlink():assert src in p.parents,p
for p in src.rglob('*'):
 q=extras/p.relative_to(src)
 if not q.exists() and not q.is_symlink():continue
 if p.is_symlink():assert q.is_symlink() and p.readlink()==q.readlink(),q
 elif p.is_dir():assert q.is_dir() and not q.is_symlink(),q
 elif p.is_file():assert q.is_file() and not q.is_symlink() and hashlib.sha256(p.read_bytes()).digest()==hashlib.sha256(q.read_bytes()).digest(),q
 else:raise ValueError(p)
PYINSTALL
 cp -a "$d$extras/." "$extras/"
 rm -rf "$b" "$d"
done
# Real async timer completion and a default accessible value object. No network
# connection, external application access, or accessibility daemon activation.
mkdir "$out/smoke"
cat > "$out/smoke/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.27)
project(NobleExtrasSmoke LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
find_package(Qt6 6.10.3 EXACT CONFIG REQUIRED COMPONENTS Core Gui Widgets DBus Network)
find_package(QCoro6 0.10.0 EXACT CONFIG REQUIRED COMPONENTS Core DBus Network Quick Qml)
find_package(QAccessibilityClient6 0.6.0 EXACT CONFIG REQUIRED)
add_executable(smoke smoke.cpp)
target_link_libraries(smoke PRIVATE Qt6::Core QCoro::Core QCoro::DBus QCoro::Network QAccessibilityClient6)
CMAKE
cat > "$out/smoke/smoke.cpp" <<'CPP'
#include <QCoroTask>
#include <QCoroTimer>
#include <QCoreApplication>
#include <QTimer>
#include <QDebug>
#include <qaccessibilityclient/accessibleobject.h>
QCoro::Task<> runTimer(){
 QTimer timer;
 timer.setSingleShot(true);
 timer.start(50);
 co_await timer;
 QAccessibleClient::AccessibleObject a;
 if(a.isValid()){qApp->exit(2);co_return;}
 qInfo()<<"Native QCoro timer completed and QAccessibilityClient default object verified, Qt"<<qVersion();
 qApp->exit(0);
}
int main(int argc,char**argv){
 QCoreApplication app(argc,argv);
 if(QString::fromLatin1(qVersion())!="6.10.3")return 1;
 QTimer::singleShot(0,runTimer);
 QTimer::singleShot(5000,&app,[&app](){app.exit(3);});
 return app.exec();
}
CPP
cmake -S "$out/smoke" -B "$out/smoke-build" -G Ninja -DCMAKE_PREFIX_PATH="$extras;$plasma;$helpers;$kf;$qt;$wl" -DCMAKE_BUILD_RPATH="$extras/lib;$plasma/lib;$helpers/lib;$kf/lib;$qt/lib;$wl/lib"
cmake --build "$out/smoke-build" --parallel 2
ldd "$out/smoke-build/smoke" | tee "$out/runtime-ldd.log"
dbus-run-session -- "$out/smoke-build/smoke" 2>&1 | tee "$out/runtime-smoke.log"
python3 - "$base" "$prefix" "$out" <<'PYVERIFY'
import pathlib,sys,hashlib,re,subprocess,collections
base,prefix,out=map(pathlib.Path,sys.argv[1:]);base=base/prefix.relative_to('/')
def digest(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
extras=prefix/'plasma-extras-6.6.7';pfx=str(prefix)
oldfiles={p.relative_to(base).as_posix():digest(p) for p in base.rglob('*') if p.is_file() and not p.is_symlink()}
oldlinks={p.relative_to(base).as_posix():str(p.readlink()) for p in base.rglob('*') if p.is_symlink()}
afterfiles={p.relative_to(prefix).as_posix():digest(p) for p in prefix.rglob('*') if p.is_file() and not p.is_symlink() and extras not in p.parents}
afterlinks={p.relative_to(prefix).as_posix():str(p.readlink()) for p in prefix.rglob('*') if p.is_symlink() and extras not in p.parents}
assert oldfiles==afterfiles and len(oldfiles)==41409 and oldlinks==afterlinks and len(oldlinks)==24882
abi_pattern=r'(?:GLIBCXX|CXXABI)_[A-Za-z0-9_.]+'
stdabi=set(re.findall(abi_pattern,(out/'noble-libstdcxx-versions.log').read_text()))
elf=0
with (out/'payload.sha256').open('w') as f,(out/'new-elf-ldd.log').open('w') as l:
 for p in sorted(extras.rglob('*')):
  if not p.is_file() or p.is_symlink():continue
  f.write(f'{digest(p)}  {p.relative_to("/")}\n')
  with p.open('rb') as q:
   if q.read(4)!=b'\x7fELF':continue
  elf+=1
  assert 'AArch64' in subprocess.check_output(['readelf','-h',p],text=True),p
  v=subprocess.check_output(['readelf','--version-info',p],text=True)
  assert all(tuple(map(int,x))<=(2,39) for x in re.findall(r'GLIBC_(\d+)\.(\d+)',v)),p
  assert set(re.findall(abi_pattern,v))<=stdabi,p
  dynamic=subprocess.check_output(['readelf','-d',p],text=True)
  if '(NEEDED)' not in dynamic:continue
  r=subprocess.check_output(['ldd',p],text=True);l.write(str(p)+'\n'+r+'\n');assert 'not found' not in r,p
  for name,link in re.findall(r'(libQt6\S+|libQCoro6\S+|libqaccessibilityclient\S+)\s+=>\s+(\S+)',r):
   expect=pfx+('/qt-6.10.3/lib/' if name.startswith('libQt6') else '/plasma-extras-6.6.7/lib/')
   assert link.startswith(expect),(p,name,link)
assert elf>=6, f'Expected five QCoro shared libraries and QAccessibilityClient, got {elf}'
for component in ('Core','DBus','Network','Quick','Qml'):
 assert (extras/'lib'/f'libQCoro6{component}.so').is_symlink(), component
assert (extras/'lib'/'libqaccessibilityclient-qt6.so').is_symlink()
print('Unchanged native base',len(oldfiles),len(oldlinks),'new ELF files',elf)
(out/'base-receipt.log').write_text(f'Input stage2 exact ZIP SHA256 8e3ce7f898b1589a3bf63b73243bdea1d43dec4471c607859d153af88f2510c3; unchanged {len(oldfiles)} files and {len(oldlinks)} symlinks. No system Qt linked. New native ELFs {elf}.\n')
PYVERIFY
tar -C / -czf "$out/plasma-extras-payload.tar.gz" opt/switch-plasma6/plasma-extras-6.6.7
cp "$source/VERIFIED-NOBLE-EXTRAS.json" "$out/"
cp -a "$source/corresponding-source" "$out/"
