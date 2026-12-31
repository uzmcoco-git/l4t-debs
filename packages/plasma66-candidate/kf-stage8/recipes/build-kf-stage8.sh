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
export PKG_CONFIG_PATH="$kf/share/pkgconfig:$kf/lib/pkgconfig:$qt/lib/pkgconfig:$wl/lib/pkgconfig"
export CMAKE_PREFIX_PATH="$kf:$qt:$wl" CC=gcc CXX=g++ SOURCE_DATE_EPOCH=1798632000
"$qt/bin/qtpaths" --qt-version | grep -Fx 6.10.3
pkg-config --modversion wayland-client | grep -Fx 1.26.0
for qmodule in Qt6Core Qt6Gui Qt6DBus Qt6Widgets; do
  pkg-config --modversion "$qmodule" | grep -Fx 6.10.3
  pkg-config --variable=pcfiledir "$qmodule" | grep -Fx "$qt/lib/pkgconfig"
done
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
# Verify staged installation doesn't silently discard writes outside the private prefix.
verify_stage() {
 python3 - "$1" "$kf" <<'PY'
import pathlib,sys
stage=pathlib.Path(sys.argv[1]);valid=stage/pathlib.Path(sys.argv[2]).relative_to('/')
assert valid.is_dir()
for p in stage.rglob('*'):
 if p.is_file() or p.is_symlink():assert valid in p.parents,p
PY
}
for m in kio kdav knotifyconfig kparts kcmutils ktexteditor;do
  b="$out/build-$m";d="$out/stage-$m";mkdir "$d";extra=()
  case "$m" in
    kio) extra=(-DKIOCORE_ONLY=OFF -DKIOGUI_ONLY=OFF -DUSE_DBUS=ON -DWITH_X11=ON -DWITH_WAYLAND=ON -DBUILD_DESIGNERPLUGIN=ON);;
    knotifyconfig) extra=(-DUSE_DBUS=ON);;
    kcmutils) extra=(-DUSE_DBUS=ON -DTOOLS_ONLY=OFF);;
    ktexteditor) extra=(-DENABLE_KAUTH=ON -DENABLE_PCH=OFF);;
  esac
  cmake -S "$source/$m-6.24.1" -B "$b" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$kf" -DCMAKE_PREFIX_PATH="$kf;$qt;$wl" \
    -DQT_MAJOR_VERSION=6 -DBUILD_TESTING=OFF -DBUILD_QCH=OFF -DKDE_INSTALL_USE_QT_SYS_PATHS=OFF \
    -DKDE_INSTALL_LIBDIR=lib -DKDE_INSTALL_QTPLUGINDIR=lib/qt6/plugins -DKDE_INSTALL_QMLDIR=lib/qt6/qml \
    -DKDE_INSTALL_SYSTEMDUSERUNITDIR=lib/systemd/user -DKDE_INSTALL_DBUSSERVICEDIR=share/dbus-1/services \
    -DCMAKE_INSTALL_RPATH="$kf/lib;$qt/lib;$wl/lib" -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF "${extra[@]}" \
    2>&1 | tee "$out/$m-configure.log"
  cmake --build "$b" --parallel 2 2>&1 | tee "$out/$m-build.log"
  DESTDIR="$d" cmake --install "$b" 2>&1 | tee "$out/$m-install.log"
  verify_stage "$d";merge_stage "$d$kf";rm -rf "$b" "$d"
done
mkdir "$out/smoke"
cat > "$out/smoke/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.27)
project(KFStage8Smoke LANGUAGES CXX)
find_package(Qt6 6.10.3 EXACT CONFIG REQUIRED COMPONENTS Core Gui Widgets)
find_package(KF6KIO 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6DAV 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6NotifyConfig 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6Parts 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6KCMUtils 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6TextEditor 6.24.1 EXACT CONFIG REQUIRED)
add_executable(smoke smoke.cpp)
target_link_libraries(smoke PRIVATE Qt6::Core Qt6::Gui Qt6::Widgets KF6::KIOCore KF6::KIOWidgets KF6::KIOFileWidgets KF6::DAV KF6::NotifyConfig KF6::Parts KF6::KCMUtils KF6::TextEditor)
CMAKE
cat > "$out/smoke/smoke.cpp" <<'CPP'
#include <QApplication>
#include <QUrl>
#include <QScopedPointer>
#include <KIO/UDSEntry>
#include <KDAV/DavUrl>
#include <KDAV/Enums>
#include <KNotifyConfigWidget>
#include <KParts/Part>
#include <KCMultiDialog>
#include <KTextEditor/Editor>
#include <KTextEditor/Document>
#include <iostream>
int main(int argc,char **argv) {
 QApplication app(argc,argv);
 if(QString::fromLatin1(qVersion())!="6.10.3")return 1;
 KIO::UDSEntry item;
 item.fastInsert(KIO::UDSEntry::UDS_NAME,QStringLiteral("test"));
 if(item.stringValue(KIO::UDSEntry::UDS_NAME)!="test")return 2;
 QUrl u(QStringLiteral("https://example.invalid/calendar/"));
 KDAV::DavUrl url(u,KDAV::CalDav);
 if(url.url()!=u)return 3; // Constructs a value only; no network connection.
 KNotifyConfigWidget notifications(nullptr);
 KParts::Part part;
 KCMultiDialog dialog;
 auto *editor=KTextEditor::Editor::instance();
 if(!editor)return 4;
 QScopedPointer<KTextEditor::Document> doc(editor->createDocument(nullptr));
 if(!doc || !doc->setText(QStringLiteral("Türkçe deneme")) || doc->text()!=QStringLiteral("Türkçe deneme"))return 5;
 std::cout<<"KF6 6.24.1 stage8 native consumer smoke passed; full KIO/KDAV/KNotifyConfig/KParts/KCMUtils/KTextEditor, Qt 6.10.3; no network or disk changes\n";
}
CPP
cmake -S "$out/smoke" -B "$out/smoke-build" -G Ninja -DCMAKE_PREFIX_PATH="$kf;$qt;$wl" -DCMAKE_BUILD_RPATH="$kf/lib;$qt/lib;$wl/lib"
cmake --build "$out/smoke-build" --parallel 2
export QT_PLUGIN_PATH="$kf/lib/qt6/plugins:$qt/plugins" QML2_IMPORT_PATH="$kf/lib/qt6/qml:$qt/qml" XDG_DATA_DIRS="$kf/share:/usr/share"
ldd "$out/smoke-build/smoke" | tee "$out/runtime-ldd.log"
! grep -q 'not found' "$out/runtime-ldd.log"
awk -v q="$qt/lib/" -v k="$kf/lib/" '/libQt6.* =>/ {if(index($3,q)!=1){print "Unexpected Qt library: "$0;bad=1}} /libKF6.* =>/ {if(index($3,k)!=1){print "Unexpected KF library: "$0;bad=1}} END{exit bad}' "$out/runtime-ldd.log"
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
assert counts.get('kf6-6.24.1',0)>180 and counts.get('qt-6.10.3',0)==317 and counts.get('wayland-1.26.0',0)==5
PYTHON
tar -C / -czf "$out/kf-stage8-combined-payload.tar.gz" opt/switch-plasma6/qt-6.10.3 opt/switch-plasma6/wayland-1.26.0 opt/switch-plasma6/kf6-6.24.1
cp "$source/VERIFIED-KF-STAGE8-SOURCES.json" "$out/"
cp -a "$source/corresponding-source" "$out/"
cp "$base/../combined-sdk-verification.json" "$out/"
