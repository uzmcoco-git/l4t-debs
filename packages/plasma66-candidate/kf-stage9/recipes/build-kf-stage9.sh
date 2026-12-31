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
# Purpose requires the installed org.kde.prison QML module at configure time.
# Rebuild Noble's authenticated, patched Poppler against the private Qt ABI.
# The distro Qt6 wrapper brought in /lib/aarch64-linux-gnu/libQt6Gui.so.6.
poppler=$(realpath "$4")
# Match Noble's available PDF signature backend. Preserve NSS3; only omit
# GPGME when the authenticated distribution binary itself has no such backend.
readelf -d /usr/lib/aarch64-linux-gnu/libpoppler.so | tee "$out/poppler-noble-backends.log"
grep -q 'libnss3.so' "$out/poppler-noble-backends.log"
if grep -Ei '\(NEEDED\).*libgpgme' "$out/poppler-noble-backends.log"; then
  echo 'Noble has a GPGME backend; refusing to omit it' >&2; exit 1
fi
grep -inE 'ENABLE_GPGME|ENABLE_NSS3' "$poppler/source/debian/rules" | tee "$out/poppler-noble-rules.log" || true
b="$out/build-poppler";d="$out/stage-poppler";mkdir "$d"
cmake -S "$poppler/source" -B "$b" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$kf" -DCMAKE_INSTALL_LIBDIR=lib \
  -DCMAKE_PREFIX_PATH="$kf;$qt;$wl" -DQt6_DIR="$qt/lib/cmake/Qt6" \
  -DCMAKE_INSTALL_RPATH="$kf/lib;$qt/lib;$wl/lib" -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF \
  -DENABLE_QT5=OFF -DENABLE_QT6=ON -DENABLE_CPP=OFF -DENABLE_GLIB=OFF -DENABLE_UTILS=OFF \
  -DENABLE_GPGME=OFF -DENABLE_NSS3=ON \
  -DBUILD_GTK_TESTS=OFF -DBUILD_QT5_TESTS=OFF -DBUILD_QT6_TESTS=OFF -DBUILD_CPP_TESTS=OFF \
  -DENABLE_UNSTABLE_API_ABI_HEADERS=ON -DBUILD_TESTING=OFF \
  2>&1 | tee "$out/poppler-configure.log"
cmake --build "$b" --parallel 2 2>&1 | tee "$out/poppler-build.log"
DESTDIR="$d" cmake --install "$b" 2>&1 | tee "$out/poppler-install.log"
verify_stage "$d";merge_stage "$d$kf"
test -e "$kf/lib/libpoppler-qt6.so"
test -e "$kf/lib/libpoppler.so"
readelf -d "$kf/lib/libpoppler.so" | tee "$out/poppler-private-backends.log"
grep -q 'libnss3.so' "$out/poppler-private-backends.log"
for module in poppler poppler-qt6;do
  pkg-config --variable=pcfiledir "$module" | grep -Fx "$kf/lib/pkgconfig"
done
ldd "$kf/lib/libpoppler-qt6.so" | tee "$out/poppler-qt6-ldd.log"
! grep -q 'not found' "$out/poppler-qt6-ldd.log"
awk -v q="$qt/lib/" -v k="$kf/lib/" '/libQt6.* =>/ {if(index($3,q)!=1)bad=1} /libpoppler\.so.* =>/ {if(index($3,k)!=1)bad=1;else found=1} END{exit bad||!found}' "$out/poppler-qt6-ldd.log"
mkdir -p "$out/corresponding-source/poppler-noble"
find "$poppler" -maxdepth 1 -type f -exec cp -a {} "$out/corresponding-source/poppler-noble/" \;
rm -rf "$b" "$d"
for m in kfilemetadata baloo prison purpose kuserfeedback;do
  b="$out/build-$m";d="$out/stage-$m";mkdir "$d";extra=()
  case "$m" in
    kfilemetadata) extra=(-DENABLE_MOBIPOCKET_TEXT_EXTRACTION=OFF -DPoppler_Core_LIBRARY="$kf/lib/libpoppler.so" -DPoppler_Qt6_LIBRARY="$kf/lib/libpoppler-qt6.so");;
    baloo) extra=(-DBUILD_INDEXER_SERVICE=ON -DBUILD_EXPERIMENTAL=OFF);;
    purpose) extra=(-DUSE_DBUS=ON);;
    prison) extra=(-DWITH_DMTX=ON -DWITH_ZXING=ON -DWITH_QUICK=ON -DWITH_MULTIMEDIA=ON);;
    kuserfeedback) extra=(-DENABLE_SURVEY_TARGET_EXPRESSIONS=ON -DENABLE_CONSOLE=ON -DENABLE_PHP=OFF -DENABLE_PHP_UNIT=OFF -DENABLE_DOCS=OFF);;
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
project(KFStage9Smoke LANGUAGES CXX)
find_package(Qt6 6.10.3 EXACT CONFIG REQUIRED COMPONENTS Core Gui Widgets)
find_package(KF6FileMetaData 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6Baloo 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6Purpose 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6Prison 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6UserFeedback 6.24.1 EXACT CONFIG REQUIRED)
add_executable(smoke smoke.cpp)
target_link_libraries(smoke PRIVATE Qt6::Core Qt6::Gui Qt6::Widgets KF6::FileMetaData KF6::Baloo KF6::Purpose KF6::Prison KF6::UserFeedbackCore)
CMAKE
cat > "$out/smoke/smoke.cpp" <<'CPP'
#include <QApplication>
#include <QImage>
#include <QSizeF>
#include <KFileMetaData/ExtractorCollection>
#include <Baloo/Query>
#include <Purpose/AlternativesModel>
#include <Prison/Barcode>
#include <KUserFeedback/ApplicationVersionSource>
#include <iostream>
int main(int argc,char **argv) {
 QApplication app(argc,argv);
 app.setApplicationVersion(QStringLiteral("1.0"));
 if(QString::fromLatin1(qVersion())!="6.10.3")return 1;
 KFileMetaData::ExtractorCollection extractors;
 if(extractors.fetchExtractors(QStringLiteral("application/pdf")).isEmpty())return 2;
 Baloo::Query query; query.setSearchString(QStringLiteral("example"));
 if(query.searchString()!=QStringLiteral("example"))return 3; // no index access
 Purpose::AlternativesModel alternatives; // no sharing action
 auto barcode=Prison::Barcode::create(Prison::QRCode);
 if(!barcode)return 4;
 barcode->setData(QStringLiteral("native smoke test"));
 if(barcode->toImage(QSizeF(256,256)).isNull())return 5;
 KUserFeedback::ApplicationVersionSource version;
 if(!version.data().isValid())return 6; // local version only, no provider or network
 std::cout<<"KF6 6.24.1 stage9 native consumer smoke passed; FileMetaData PDF plugin, Baloo, Purpose, QR code, UserFeedback local source; Qt 6.10.3\n";
}
CPP
cmake -S "$out/smoke" -B "$out/smoke-build" -G Ninja -DCMAKE_PREFIX_PATH="$kf;$qt;$wl" -DCMAKE_BUILD_RPATH="$kf/lib;$qt/lib;$wl/lib"
cmake --build "$out/smoke-build" --parallel 2
export QT_PLUGIN_PATH="$kf/lib/qt6/plugins:$qt/plugins" QML2_IMPORT_PATH="$kf/lib/qt6/qml:$qt/qml" XDG_DATA_DIRS="$kf/share:/usr/share"
ldd "$out/smoke-build/smoke" | tee "$out/runtime-ldd.log"
! grep -q 'not found' "$out/runtime-ldd.log"
awk -v q="$qt/lib/" -v k="$kf/lib/" '/libQt6.* =>/ {if(index($3,q)!=1){print "Unexpected Qt library: "$0;bad=1}} /libKF6.* =>/ {if(index($3,k)!=1){print "Unexpected KF library: "$0;bad=1}} END{exit bad}' "$out/runtime-ldd.log"
# Check every newly added shared object and executable, in particular optional
# extraction plugins (Poppler, TagLib, AppImage). Do not accept mixed Qt/KF.
python3 - "$base$kf" "$kf" "$out" <<'PY'
import pathlib,subprocess,sys,re
base,kf,out=map(pathlib.Path,sys.argv[1:])
q='/opt/switch-plasma6/qt-6.10.3/lib/';k=str(kf)+'/lib/'
pdf=False
with (out/'new-elf-ldd.log').open('w') as f:
 for p in sorted(kf.rglob('*')):
  if p.is_symlink() or not p.is_file() or (base/p.relative_to(kf)).exists():continue
  with p.open('rb') as a:
   if a.read(4)!=b'\x7fELF':continue
  v=subprocess.check_output(['readelf','-d',p],text=True)
  if '(NEEDED)' not in v:continue
  r=subprocess.run(['ldd',p],text=True,capture_output=True,check=True)
  f.write(str(p)+'\n'+r.stdout+'\n')
  assert 'not found' not in r.stdout,p
  for line in r.stdout.splitlines():
   m=re.search(r'(libQt6\S+|libKF6\S+)\s+=>\s+(\S+)',line)
   if m:assert m[2].startswith(q if m[1].startswith('libQt6') else k),(p,line)
  if 'libpoppler-qt6' in r.stdout and 'kfilemetadata_popplerextractor' in p.name:
   assert re.search(r'libpoppler-qt6\S+\s+=>\s+'+re.escape(k),r.stdout),(p,r.stdout)
   pdf=True
assert pdf,'No PDF extractor dependency found'
PY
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
assert counts.get('kf6-6.24.1',0)>222 and counts.get('qt-6.10.3',0)==317 and counts.get('wayland-1.26.0',0)==5
PYTHON
tar -C / -czf "$out/kf-stage9-combined-payload.tar.gz" opt/switch-plasma6/qt-6.10.3 opt/switch-plasma6/wayland-1.26.0 opt/switch-plasma6/kf6-6.24.1
cp "$source/VERIFIED-KF-STAGE9-SOURCES.json" "$out/"
cp -a "$source/corresponding-source" "$out/"
