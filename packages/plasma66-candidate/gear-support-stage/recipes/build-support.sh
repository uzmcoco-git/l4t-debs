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
gear=$prefix/gear-support-qt6;mkdir "$gear"
export PATH="$gear/bin:$PATH" PKG_CONFIG_PATH="$gear/lib/pkgconfig:$gear/share/pkgconfig:$PKG_CONFIG_PATH" CMAKE_PREFIX_PATH="$gear:$CMAKE_PREFIX_PATH"
export QT_PLUGIN_PATH="$gear/lib/qt6/plugins:$QT_PLUGIN_PATH" QML2_IMPORT_PATH="$gear/lib/qt6/qml:$QML2_IMPORT_PATH" QML_IMPORT_PATH="$gear/lib/qt6/qml:$QML_IMPORT_PATH" XDG_DATA_DIRS="$gear/share:$XDG_DATA_DIRS"
mkdir -m700 "$out/smoke-home" "$out/smoke-runtime"
for m in kcolorpicker kimageannotator kdsoap kdsoap-ws-discovery-client packagekit-qt phonon phonon-backend-vlc kio-fuse;do
 b="$out/build-$m";d="$out/stage-$m";mkdir "$d"
 extra=()
 case "$m" in
  kcolorpicker|kimageannotator) extra=(-DBUILD_WITH_QT6=ON -DBUILD_TESTS=ON -DBUILD_EXAMPLE=ON);;
  kdsoap) extra=(-DKDSoap_QT6=ON -DKDSoap_TESTS=OFF -DKDSoap_EXAMPLES=ON -DKDSoap_DOCS=OFF);;
  kdsoap-ws-discovery-client) extra=(-DQT_MAJOR_VERSION=6);;
  packagekit-qt) extra=(-DBUILD_WITH_QT6=ON);;
  phonon|phonon-backend-vlc) extra=(-DPHONON_BUILD_QT5=OFF -DPHONON_BUILD_QT6=ON);;
  kio-fuse) extra=(-DQT_MAJOR_VERSION=6 -DBUILD_WITH_QT6=ON);;
 esac
 cmake -S "$source/$m" -B "$b" -G Ninja -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=ON -DCMAKE_INSTALL_PREFIX="$gear" \
  -DCMAKE_PREFIX_PATH="$gear;$plasma;$extras;$helpers;$kf;$qt;$wl" -DCMAKE_INSTALL_RPATH="$gear/lib;$plasma/lib;$extras/lib;$helpers/lib;$kf/lib;$qt/lib;$wl/lib" \
  -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF -DCMAKE_INSTALL_LIBDIR=lib \
  -DQT_MAJOR_VERSION=6 -DBUILD_TESTING=OFF -DBUILD_QCH=OFF -DKDE_INSTALL_USE_QT_SYS_PATHS=OFF \
  -DKDE_INSTALL_LIBDIR=lib -DKDE_INSTALL_QTPLUGINDIR=lib/qt6/plugins -DKDE_INSTALL_QMLDIR=lib/qt6/qml \
  -DKDE_INSTALL_SYSCONFDIR=etc -DKDE_INSTALL_AUTOSTARTDIR=etc/xdg/autostart -DKDE_INSTALL_DBUSDIR=share/dbus-1 -DKDE_INSTALL_DBUSSYSTEMSERVICEDIR=share/dbus-1/system-services -DKDE_INSTALL_SYSTEMDUSERUNITDIR=lib/systemd/user -DKDE_INSTALL_DBUSSERVICEDIR=share/dbus-1/services \
  "${extra[@]}" 2>&1 | tee "$out/$m-configure.log"
 grep -E "Qt6(Core)?_DIR:PATH=/opt/switch-plasma6/qt-6.10.3/" "$b/CMakeCache.txt"
 ! grep -E "Qt5(Core|Gui|Widgets|Network)?_DIR:PATH=/" "$b/CMakeCache.txt"
 cmake --build "$b" --parallel 3 2>&1 | tee "$out/$m-build.log"
 if [[ "$m" == kcolorpicker || "$m" == kimageannotator ]];then
   HOME="$out/smoke-home" XDG_RUNTIME_DIR="$out/smoke-runtime" xvfb-run -a env QT_QPA_PLATFORM=xcb ctest --test-dir "$b/tests" --output-on-failure --no-tests=error 2>&1 | tee "$out/$m-tests.log"
 fi
 DESTDIR="$d" cmake --install "$b" 2>&1 | tee "$out/$m-install.log"
 # Relocate only absolute symlinks whose targets are already within our
 # private Gear prefix; keep the same target, ensure safe portable tar.
 python3 - "$d" "$gear" "$m" "$out" <<'PYINSTALL'
import hashlib,pathlib,sys,os,json
stage,gear=map(pathlib.Path,sys.argv[1:3]);m=sys.argv[3];out=pathlib.Path(sys.argv[4]);src=stage/gear.relative_to('/')
assert src.is_dir()
files={};links={};converted={}
for p in stage.rglob('*'):
 if p.is_file() or p.is_symlink():assert src in p.parents,p
for p in src.rglob('*'):
 q=gear/p.relative_to(src)
 if p.is_symlink():
  target=p.readlink()
  if target.is_absolute():
   assert target.is_relative_to(gear),(p,target)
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
 cp -a "$d$gear/." "$gear/"
 rm -rf "$b" "$d"
done
# Prove private native CMake targets resolve and actual image widgets work.
test -x "$gear/lib/libexec/kio-fuse"
"$gear/lib/libexec/kio-fuse" --version | tee "$out/kio-fuse-version.log"
grep -F 'KIO FUSE version' "$out/kio-fuse-version.log"
mkdir "$out/smoke"
cat > "$out/smoke/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.27)
project(GearSupportSmoke LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 23)
find_package(Qt6 6.10.3 EXACT CONFIG REQUIRED COMPONENTS Core Gui Widgets Network DBus Svg)
find_package(kColorPicker-Qt6 CONFIG REQUIRED)
find_package(kImageAnnotator-Qt6 CONFIG REQUIRED)
find_package(KDSoap-qt6 CONFIG REQUIRED)
find_package(KDSoapWSDiscoveryClient CONFIG REQUIRED)
find_package(PackageKitQt6 CONFIG REQUIRED)
find_package(Phonon4Qt6 CONFIG REQUIRED)
add_executable(smoke smoke.cpp)
target_link_libraries(smoke PRIVATE Qt6::Widgets Qt6::Network Qt6::DBus kColorPicker::kColorPicker kImageAnnotator::kImageAnnotator KDSoap::WSDiscoveryClient PK::packagekitqt6 Phonon::phonon4qt6)
CMAKE
cat > "$out/smoke/smoke.cpp" <<'CPP'
#include <QApplication>
#include <QPixmap>
#include <QColor>
#include <kColorPicker/KColorPicker.h>
#include <kImageAnnotator/KImageAnnotator.h>
#include <KDSoapWSDiscoveryClient/WSDiscoveryClient>
#include <QDebug>
#include <QLibrary>
int main(int argc,char **argv) {
 QApplication app(argc,argv);
 if (QString::fromLatin1(qVersion())!="6.10.3") return 1;
 kColorPicker::KColorPicker picker(true);
 picker.setColor(Qt::red);
 if (picker.color()!=QColor(Qt::red)) return 2;
 kImageAnnotator::KImageAnnotator annotator;
 QPixmap canvas(64,48);canvas.fill(Qt::green);
 annotator.loadImage(canvas);annotator.show();app.processEvents();
 auto result=annotator.image();
 if(result.isNull() || result.size()!=canvas.size())return 3;
 WSDiscoveryClient client; // no network discovery request
 QLibrary packagekit("/opt/switch-plasma6/gear-support-qt6/lib/libpackagekitqt6.so");
 QLibrary phonon("/opt/switch-plasma6/gear-support-qt6/lib/libphonon4qt6.so");
 QLibrary backend("/opt/switch-plasma6/gear-support-qt6/lib/qt6/plugins/phonon4qt6_backend/phonon_vlc_qt6.so");
 for (auto *library : {&packagekit,&phonon,&backend}) if (!library->load()) {qCritical()<<library->errorString();return 4;}
 qInfo()<<"Native Qt6 color picker and annotation canvas, KDSoap WSDiscovery client created, PackageKit and Phonon VLC backend loaded";
 return 0;
}
CPP
cmake -S "$out/smoke" -B "$out/smoke-build" -G Ninja -DCMAKE_PREFIX_PATH="$gear;$plasma;$extras;$helpers;$kf;$qt;$wl" -DCMAKE_BUILD_RPATH="$gear/lib;$plasma/lib;$extras/lib;$helpers/lib;$kf/lib;$qt/lib;$wl/lib"
cmake --build "$out/smoke-build" --parallel 2
HOME="$out/smoke-home" XDG_RUNTIME_DIR="$out/smoke-runtime" xvfb-run -a env QT_QPA_PLATFORM=xcb "$out/smoke-build/smoke" 2>&1 | tee "$out/runtime-smoke.log"
ldd "$out/smoke-build/smoke" | tee "$out/runtime-ldd.log"
python3 - "$base" "$prefix" "$out" <<'PYVERIFY'
import pathlib,sys,hashlib,re,subprocess,json,collections
base,prefix,out=map(pathlib.Path,sys.argv[1:]);base=base/prefix.relative_to('/')
def digest(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
gear=prefix/'gear-support-qt6';pfx=str(prefix)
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
  for name,link in re.findall(r'(libQt6\S+|libKF6\S+|libKExiv2Qt6\S+|libPlasmaActivities\S+|libkonsole\S+|libkate\S+|libkerfuffle\S+|libkColorPicker\S+|libkImageAnnotator\S+|libkdsoap\S+|libKDSoap\S+|libpackagekitqt6\S+|libphonon4qt6\S+)\s+=>\s+(\S+)',r):
   if name.startswith('libQt6'):expect=[pfx+'/qt-6.10.3/lib/']
   elif name.startswith(('libKF6BalooWidgets','libKF6KExiv2','libKExiv2Qt6','libkonsole','libkate','libkerfuffle','libkColorPicker','libkImageAnnotator','libkdsoap','libKDSoap','libpackagekitqt6','libphonon4qt6')):expect=[pfx+'/gear-support-qt6/lib/']
   elif name.startswith('libPlasmaActivities'):expect=[pfx+'/plasma-6.6.7/lib/']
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
assert elf>=8
(out/'base-receipt.log').write_text(f'Exact accepted Workspace input 46ff1cd7ecdadc01d2c2fae1c80f93299cf086e5f9239b7788cac8fedf30cfed; unchanged {len(oldfiles)} files, {len(oldlinks)} links. Gear {len(actualfiles)} files, {len(actuallinks)} links, {elf} native ELF; separate per-source ownership manifests.\n')
print('Gear files, links, ELF:',len(actualfiles),len(actuallinks),elf)
PYVERIFY
tar -C / -czf "$out/gear-support-payload.tar.gz" opt/switch-plasma6/gear-support-qt6
cp "$source/VERIFIED-GEAR-SUPPORT-SOURCES.json" "$out/"
cp -a "$source/corresponding-source" "$out/"
cp "$source"/*-source-extract.log "$out/"
cp "$base/workspace-link-normalization.json" "$out/"
cp "$out/smoke/smoke.cpp" "$out/support-smoke.cpp"
cp "$out/smoke/CMakeLists.txt" "$out/support-smoke-CMakeLists.txt"
