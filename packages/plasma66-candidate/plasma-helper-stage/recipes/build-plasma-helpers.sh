#!/usr/bin/env bash
# Independent native CI builds of Plasma 6.6.7 support libraries.
set -euo pipefail
umask 022
[[ $(uname -m) == aarch64 && $(dpkg --print-architecture) == arm64 ]]
. /etc/os-release
[[ "$ID:$VERSION_CODENAME" == ubuntu:noble ]]
gcc-14 -dumpfullversion | grep -E '^14\.'
getconf GNU_LIBC_VERSION | grep -Fx 'glibc 2.39'
base=$(realpath "$1");source=$(realpath "$2");out=$(realpath -m "$3")
[[ ! -e "$out" ]];mkdir "$out"
prefix=/opt/switch-plasma6
qt=$prefix/qt-6.10.3;wl=$prefix/wayland-1.26.0;kf=$prefix/kf6-6.24.1;helpers=$prefix/plasma-helpers-6.6.7
test ! -e "$prefix"
sudo install -d -m 0755 -o "$(id -u)" -g "$(id -g)" "$prefix"
cp -a "$base$qt" "$qt";cp -a "$base$wl" "$wl";cp -a "$base$kf" "$kf";mkdir "$helpers"
unset QT_PLUGIN_PATH QML2_IMPORT_PATH QML_IMPORT_PATH QT_QPA_PLATFORM LD_LIBRARY_PATH CMAKE_PREFIX_PATH LD_PRELOAD
export PATH="$helpers/bin:$kf/bin:$qt/bin:$qt/libexec:$wl/bin:$PATH"
export PKG_CONFIG_PATH="$helpers/share/pkgconfig:$helpers/lib/pkgconfig:$kf/share/pkgconfig:$kf/lib/pkgconfig:$qt/lib/pkgconfig:$wl/lib/pkgconfig"
export CMAKE_PREFIX_PATH="$helpers:$kf:$qt:$wl" CC=gcc-14 CXX=g++-14 SOURCE_DATE_EPOCH=1798632000
"$qt/bin/qtpaths" --qt-version | grep -Fx 6.10.3
pkg-config --modversion wayland-client | grep -Fx 1.26.0
dpkg-query -W gcc-14 g++-14 libstdc++6 libgcc-s1 hwdata | tee "$out/native-toolchain.log"
readelf --version-info /usr/lib/aarch64-linux-gnu/libstdc++.so.6 > "$out/noble-libstdcxx-versions.log"
python3 - "$source" "$helpers" > "$out/patches.log" <<'PY'
import pathlib,sys,difflib
s,prefix=sys.argv[1:];s=pathlib.Path(s)
def patch(file,old,new):
 p=s/file;v=p.read_text();assert v.count(old)==1,(file,old)
 n=v.replace(old,new);p.write_text(n)
 print(''.join(difflib.unified_diff(v.splitlines(True),n.splitlines(True),fromfile=file,tofile=file)))
patch('libdisplay-info-0.3.0/di-edid-decode/meson.build','\tinstall: true,',f"\tinstall_rpath: '{prefix}/lib',\n\tinstall: true,")
patch('pulseaudio-qt-1.8.1/src/CMakeLists.txt','${KDE_INSTALL_INCLUDEDIR_KF5}/KF6PulseAudioQt/','${KDE_INSTALL_INCLUDEDIR_KF}/KF6PulseAudioQt/')
PY
merge_stage(){
 local d="$1"
 python3 - "$d" "$helpers" <<'PY'
import hashlib,pathlib,sys
stage,helpers=map(pathlib.Path,sys.argv[1:]);src=stage/helpers.relative_to('/')
assert src.is_dir()
for p in stage.rglob('*'):
 if p.is_file() or p.is_symlink():assert src in p.parents,p
for p in src.rglob('*'):
 q=helpers/p.relative_to(src)
 if not q.exists() and not q.is_symlink():continue
 if p.is_symlink():assert q.is_symlink() and p.readlink()==q.readlink()
 elif p.is_dir():assert q.is_dir() and not q.is_symlink()
 elif p.is_file():assert q.is_file() and not q.is_symlink() and hashlib.sha256(p.read_bytes()).digest()==hashlib.sha256(q.read_bytes()).digest()
 else:raise ValueError(p)
PY
 cp -a "$d$helpers/." "$helpers/"
}
b="$out/build-libdisplay-info";d="$out/stage-libdisplay-info";mkdir "$d"
meson setup "$b" "$source/libdisplay-info-0.3.0" --prefix="$helpers" --libdir=lib --buildtype=release --wrap-mode=nodownload 2>&1 | tee "$out/libdisplay-info-configure.log"
meson compile -C "$b" -j2 2>&1 | tee "$out/libdisplay-info-build.log"
meson test -C "$b" --print-errorlogs decode-qemu print-qemu decode-cvt print-cvt 2>&1 | tee "$out/libdisplay-info-test.log"
DESTDIR="$d" meson install -C "$b" --no-rebuild 2>&1 | tee "$out/libdisplay-info-install.log"
merge_stage "$d";rm -rf "$b" "$d"
pkg-config --modversion libdisplay-info | grep -Fx 0.3.0
pkg-config --variable=pcfiledir libdisplay-info | grep -Fx "$helpers/lib/pkgconfig"
"$helpers/bin/di-edid-decode" "$source/libdisplay-info-0.3.0/test/data/cvt.edid" > "$out/libdisplay-info-native-smoke.log"
grep -Fx "EDID conformity: PASS" "$out/libdisplay-info-native-smoke.log"
for m in pulseaudio-qt-1.8.1 kirigami-addons-1.13.1;do
 b="$out/build-$m";d="$out/stage-$m";mkdir "$d"
 cmake -S "$source/$m" -B "$b" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$helpers" \
 -DCMAKE_PREFIX_PATH="$helpers;$kf;$qt;$wl" -DCMAKE_INSTALL_RPATH="$helpers/lib;$kf/lib;$qt/lib;$wl/lib" \
 -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF -DCMAKE_INSTALL_LIBDIR=lib -DQT_MAJOR_VERSION=6 \
 -DBUILD_TESTING=OFF -DBUILD_QCH=OFF -DBUILD_EXAMPLES=OFF -DKDE_INSTALL_USE_QT_SYS_PATHS=OFF \
 -DKDE_INSTALL_LIBDIR=lib -DKDE_INSTALL_QTPLUGINDIR=lib/qt6/plugins -DKDE_INSTALL_QMLDIR=lib/qt6/qml \
 -DKDE_INSTALL_SYSTEMDUSERUNITDIR=lib/systemd/user -DKDE_INSTALL_DBUSSERVICEDIR=share/dbus-1/services \
 2>&1 | tee "$out/$m-configure.log"
 cmake --build "$b" --parallel 2 2>&1 | tee "$out/$m-build.log"
 DESTDIR="$d" cmake --install "$b" 2>&1 | tee "$out/$m-install.log"
 merge_stage "$d";rm -rf "$b" "$d"
done
mkdir "$out/smoke"
cat > "$out/smoke/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.27)
project(HelperSmoke LANGUAGES CXX)
find_package(Qt6 6.10.3 EXACT CONFIG REQUIRED COMPONENTS Core Gui Widgets Quick Qml)
find_package(KF6PulseAudioQt 1.8.1 EXACT CONFIG REQUIRED)
find_package(KF6KirigamiAddons 1.13.1 EXACT CONFIG REQUIRED)
add_executable(smoke smoke.cpp)
target_link_libraries(smoke PRIVATE Qt6::Core Qt6::Gui Qt6::Widgets Qt6::Quick Qt6::Qml KF6::PulseAudioQt)
CMAKE
cat > "$out/smoke/smoke.cpp" <<'CPP'
#include <QApplication>
#include <QQmlEngine>
#include <QQmlComponent>
#include <QUrl>
#include <QLibrary>
#include <memory>
#include <iostream>
int main(int argc,char **argv) {
 QApplication app(argc,argv);
 if(QString::fromLatin1(qVersion())!="6.10.3")return 1;
 // Resolve the library without starting a pulse context or contacting audio services.
 QLibrary pa(QStringLiteral("/opt/switch-plasma6/plasma-helpers-6.6.7/lib/libKF6PulseAudioQt.so"));
 if(!pa.load()){std::cerr<<pa.errorString().toStdString();return 2;}
 QQmlEngine eng;QQmlComponent component(&eng);
 component.setData("import QtQuick\nimport org.kde.kirigamiaddons.formcard as FormCard\nItem { FormCard.FormCard {} }",QUrl());
 std::unique_ptr<QObject> obj(component.create());
 if(!obj){std::cerr<<component.errorString().toStdString();return 3;}
 std::cout<<"Native PulseAudioQt 1.8.1 load and Kirigami Addons 1.13.1 FormCard smoke passed, Qt 6.10.3\n";
}
CPP
cmake -S "$out/smoke" -B "$out/smoke-build" -G Ninja -DCMAKE_PREFIX_PATH="$helpers;$kf;$qt;$wl" -DCMAKE_BUILD_RPATH="$helpers/lib;$kf/lib;$qt/lib;$wl/lib"
cmake --build "$out/smoke-build" --parallel 2
export QT_PLUGIN_PATH="$helpers/lib/qt6/plugins:$kf/lib/qt6/plugins:$qt/plugins" QML2_IMPORT_PATH="$helpers/lib/qt6/qml:$kf/lib/qt6/qml:$qt/qml" QML_IMPORT_PATH="$helpers/lib/qt6/qml:$kf/lib/qt6/qml:$qt/qml" XDG_DATA_DIRS="$helpers/share:$kf/share:/usr/share"
ldd "$out/smoke-build/smoke" | tee "$out/runtime-ldd.log"
mkdir -m700 "$out/smoke-home" "$out/smoke-runtime"
HOME="$out/smoke-home" XDG_RUNTIME_DIR="$out/smoke-runtime" dbus-run-session -- xvfb-run -a env QT_QPA_PLATFORM=xcb QT_QUICK_BACKEND=software "$out/smoke-build/smoke" | tee "$out/runtime-smoke.log"
python3 - "$base" "$prefix" "$out" <<'PY'
import pathlib,sys,hashlib,re,subprocess
base,prefix,out=map(pathlib.Path,sys.argv[1:]);base=base/prefix.relative_to('/')
def digest(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
for p in base.rglob('*'):
 q=prefix/p.relative_to(base)
 if p.is_symlink():assert q.is_symlink() and p.readlink()==q.readlink(),p
 elif p.is_file():assert digest(p)==digest(q),p
counts={};hf=prefix/'plasma-helpers-6.6.7';pfx=str(prefix)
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
  if hf not in p.parents:continue
  needed=set(re.findall(abi_pattern,v));assert needed<=stdabi,(p,needed-stdabi)
  dynamic=subprocess.check_output(['readelf','-d',p],text=True)
  if '(NEEDED)' not in dynamic:continue
  r=subprocess.check_output(['ldd',p],text=True);l.write(str(p)+'\n'+r+'\n');assert 'not found' not in r,p
  for name,link in re.findall(r'(libQt6\S+|libKF6\S+|libdisplay-info\S+|libKirigamiAddons\S+)\s+=>\s+(\S+)',r):
   if name.startswith('libQt6'):exp=pfx+'/qt-6.10.3/lib/'
   elif name.startswith('libKF6') and not name.startswith('libKF6PulseAudioQt'):exp=pfx+'/kf6-6.24.1/lib/'
   else:exp=pfx+'/plasma-helpers-6.6.7/lib/'
   assert link.startswith(exp),(p,name,link)
print('ARM64 ELFs per component prefix:',counts)
assert counts.get('qt-6.10.3')==317 and counts.get('wayland-1.26.0')==5 and counts.get('kf6-6.24.1')==320 and counts.get('plasma-helpers-6.6.7',0)>=3
PY
tar -C / -czf "$out/plasma-helpers-combined-payload.tar.gz" opt/switch-plasma6/qt-6.10.3 opt/switch-plasma6/wayland-1.26.0 opt/switch-plasma6/kf6-6.24.1 opt/switch-plasma6/plasma-helpers-6.6.7
cp "$source/VERIFIED-PLASMA-HELPERS.json" "$out/"
cp "$source"/*-signature.log "$out/"
cp -a "$source/corresponding-source" "$out/"
