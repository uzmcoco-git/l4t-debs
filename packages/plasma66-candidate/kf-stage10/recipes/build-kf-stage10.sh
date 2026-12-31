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
helpers=$(realpath "$4")
# Exact source archives are retained; document each minimal build-only edit.
patchlog="$out/helper-patches.log"
python3 - "$helpers" "$kf" "$qt" "$wl" > "$patchlog" <<'PY'
import pathlib,sys,difflib
h,k,q,w=sys.argv[1:];h=pathlib.Path(h)
def replace(f,old,new):
 p=h/f;s=p.read_text();assert s.count(old)==1,(f,old);n=s.replace(old,new);p.write_text(n)
 print(''.join(difflib.unified_diff(s.splitlines(True),n.splitlines(True),fromfile=str(f),tofile=str(f))))
replace('jxl-source/third_party/CMakeLists.txt','  add_subdirectory(brotli)', '''  set(JXL_SAVED_BUILD_SHARED_LIBS "${BUILD_SHARED_LIBS}")
  set(BUILD_SHARED_LIBS OFF)
  set(BROTLI_BUNDLED_MODE ON CACHE INTERNAL "" FORCE)
  add_subdirectory(brotli)
  set(BUILD_SHARED_LIBS "${JXL_SAVED_BUILD_SHARED_LIBS}")''')
replace('jxl-source/lib/jxl.cmake','"libhwy libbrotlienc libbrotlidec libjxl_cms"','"libjxl_cms"')
replace('packagekitqt-source/CMakeLists.txt','set(CMAKE_INSTALL_RPATH_USE_LINK_PATH ON)','set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)')
replace('packagekitqt-source/src/packagekitqt.pc.in','-lpackagekitqt','-lpackagekitqt6')
replace('packagekitqt-source/src/packagekitqt.pc.in','Name: @LIBNAME@','Name: PackageKitQt6')
# AppStream core and Qt libraries + isolated CLI get installed rpaths,
# with no system library replacement or global LD_LIBRARY_PATH.
for f in ['appstream-source/src/meson.build','appstream-source/qt/meson.build','appstream-source/tools/meson.build']:
 replace(f,'    install: true\n)',f"    install_rpath: '{k}/lib:{q}/lib:{w}/lib',\n    install: true\n)")
# Force pkg-config selection of private Qt (Meson can otherwise auto-detect system qmake).
replace('appstream-source/qt/meson.build',"    modules: ['Core'],","    modules: ['Core'],\n    method: 'pkg-config',")
PY
configure_cmake() {
 local src="$1" b="$2";shift 2
 cmake -S "$src" -B "$b" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$kf" \
  -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_PREFIX_PATH="$kf;$qt;$wl" -DCMAKE_INSTALL_RPATH="$kf/lib;$qt/lib;$wl/lib" \
  -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF "$@"
}
install_cmake() {
 local m="$1" b="$out/build-$1" d="$out/stage-$1";mkdir "$d"
 cmake --build "$b" --parallel 2 2>&1 | tee "$out/$m-build.log"
 DESTDIR="$d" cmake --install "$b" 2>&1 | tee "$out/$m-install.log"
 verify_stage "$d";merge_stage "$d$kf";rm -rf "$b" "$d"
}
configure_cmake "$helpers/jxl-source" "$out/build-jxl" -DBUILD_SHARED_LIBS=ON -DHWY_ENABLE_INSTALL=OFF \
 -DCMAKE_POSITION_INDEPENDENT_CODE=ON -DJPEGXL_ENABLE_TOOLS=OFF -DJPEGXL_ENABLE_BENCHMARK=OFF \
 -DJPEGXL_ENABLE_EXAMPLES=OFF -DJPEGXL_ENABLE_JNI=OFF -DJPEGXL_ENABLE_SJPEG=OFF -DJPEGXL_ENABLE_SKCMS=OFF \
 -DJPEGXL_ENABLE_OPENEXR=OFF -DJPEGXL_ENABLE_DOXYGEN=OFF -DJPEGXL_ENABLE_MANPAGES=OFF \
 -DJPEGXL_ENABLE_VIEWERS=OFF -DJPEGXL_ENABLE_PLUGINS=OFF -DJPEGXL_ENABLE_TCMALLOC=OFF \
 -DJPEGXL_ENABLE_FUZZERS=OFF -DJPEGXL_FORCE_SYSTEM_LCMS2=ON -DBUILD_TESTING=OFF \
 2>&1 | tee "$out/jxl-configure.log"
install_cmake jxl
for mod in libjxl libjxl_threads libjxl_cms;do
 pkg-config --modversion "$mod" | grep -Fx 0.13.0
 pkg-config --variable=pcfiledir "$mod" | grep -Fx "$kf/lib/pkgconfig"
done
readelf -d "$kf/lib/libjxl.so" | tee "$out/jxl-needed.log"
if grep -E '\(NEEDED\).*(libbrotli|libhwy)' "$out/jxl-needed.log";then exit 1;fi
nm -D --defined-only "$kf/lib/libjxl.so" | tee "$out/jxl-exported-symbols.log"
if grep -E ' (Brotli|_ZN3hwy)' "$out/jxl-exported-symbols.log";then exit 1;fi
configure_cmake "$helpers/packagekitqt-source" "$out/build-packagekitqt" -DQt6_DIR="$qt/lib/cmake/Qt6" \
 -DPK_INTERFACES_DIR=/usr/share/dbus-1/interfaces 2>&1 | tee "$out/packagekitqt-configure.log"
install_cmake packagekitqt
pkg-config --modversion packagekitqt6 | grep -Fx 1.1.4
pkg-config --variable=pcfiledir packagekitqt6 | grep -Fx "$kf/lib/pkgconfig"
# Meson builds the signed AppStream 1.0.6 core + Qt6 against Noble GLib/YAML/xmlb.
b="$out/build-appstream";d="$out/stage-appstream";mkdir "$d"
meson setup "$b" "$helpers/appstream-source" --prefix="$kf" --libdir=lib --sysconfdir=etc --localstatedir=/var --buildtype=release \
 -Dqt=true -Dqt-versions=6 -Dapt-support=true -Dcompose=false -Dgir=false -Ddocs=false -Dapidocs=false -Dinstall-docs=false \
 2>&1 | tee "$out/appstream-configure.log"
meson compile -C "$b" -j 2 2>&1 | tee "$out/appstream-build.log"
DESTDIR="$d" meson install -C "$b" --no-rebuild 2>&1 | tee "$out/appstream-install.log"
verify_stage "$d";merge_stage "$d$kf";rm -rf "$b" "$d"
pkg-config --modversion appstream | grep -Fx 1.0.6
pkg-config --variable=pcfiledir appstream | grep -Fx "$kf/lib/pkgconfig"
"$kf/bin/appstreamcli" --version | tee "$out/appstream-version.log"
for m in kimageformats frameworkintegration;do
  extra=()
  case "$m" in
    kimageformats) extra=(-DKIMAGEFORMATS_DDS=ON -DKIMAGEFORMATS_HEIF=ON -DKIMAGEFORMATS_JXL=ON -DKIMAGEFORMATS_JP2=ON -DKIMAGEFORMATS_JXR=OFF);;
    frameworkintegration) extra=(-DBUILD_KPACKAGE_INSTALL_HANDLERS=ON -Dpackagekitqt6_DIR="$kf/lib/cmake/packagekitqt6" -DAppStreamQt_DIR="$kf/lib/cmake/AppStreamQt");;
  esac
  configure_cmake "$source/$m-6.24.1" "$out/build-$m" \
    -DQT_MAJOR_VERSION=6 -DBUILD_TESTING=OFF -DBUILD_QCH=OFF -DKDE_INSTALL_USE_QT_SYS_PATHS=OFF \
    -DKDE_INSTALL_LIBDIR=lib -DKDE_INSTALL_QTPLUGINDIR=lib/qt6/plugins -DKDE_INSTALL_QMLDIR=lib/qt6/qml \
    -DKDE_INSTALL_SYSTEMDUSERUNITDIR=lib/systemd/user -DKDE_INSTALL_DBUSSERVICEDIR=share/dbus-1/services \
    "${extra[@]}" 2>&1 | tee "$out/$m-configure.log"
  install_cmake "$m"
done
find "$kf" -name "*appstream*" -path "*kpackage*" | tee "$out/frameworkintegration-handlers.log"
grep -q appstream "$out/frameworkintegration-handlers.log"
# KApiDox is a real Python package with an upstream no-op CMake wrapper.
# Build its wheel offline using the authenticated Noble build dependencies.
d="$out/stage-kapidox";mkdir "$d" "$out/kapidox-wheel"
(cd "$source/kapidox-6.24.1"; /usr/bin/python3 -m build --wheel --no-isolation --outdir "$out/kapidox-wheel") 2>&1 | tee "$out/kapidox-build.log"
# Ubuntu's default posix_local sysconfig scheme places scripts below local/bin.
# Explicit private scheme keeps the SDK's executable and module paths coherent.
# https://installer.pypa.io/en/stable/api/destinations/
 /usr/bin/python3 - "$d" "$kf" "$out"/kapidox-wheel/*.whl <<'PY'
import sys
from pathlib import Path
import installer
from installer.destinations import SchemeDictionaryDestination
from installer.sources import WheelFile
d,prefix,wheel=sys.argv[1:]
module=str(Path(prefix)/'lib'/'python3.12'/'site-packages')
scheme={'purelib':module,'platlib':module,'headers':prefix+'/include/kapidox','scripts':prefix+'/bin','data':prefix}
destination=SchemeDictionaryDestination(scheme_dict=scheme,interpreter='/usr/bin/python3',script_kind='posix',destdir=d)
with WheelFile.open(wheel) as source:
 source.validate_record()
 installer.install(source,destination,additional_metadata={'INSTALLER':b'installer\n'})
PY
test -x "$d$kf/bin/kapidox-generate"
mapfile -t modules < <(find "$d$kf" -type d -name kapidox)
[[ ${#modules[@]} == 1 ]]
# The upstream setup.py does not declare the documentation template data.
cp -a "$source/kapidox-6.24.1/kapidox/data" "${modules[0]}/"
test -f "${modules[0]}/data/Doxyfile.global"
# Private-prefix console scripts need their Python module search path.
python3 - "$d$kf" "${modules[0]}" <<'PY'
import pathlib,sys,hashlib,base64,csv,os
base,module=map(pathlib.Path,sys.argv[1:]);rel=module.parent.relative_to(base).as_posix()
for p in (base/'bin').iterdir():
 if not p.is_file():continue
 s=p.read_text();pos=s.index('\n')+1
 if 'python' not in s[:pos]:
  if p.name=='depdiagram_generate_all':
   p.write_text(s.replace('$bindir/depdiagram-generate','$bindir/kapidox-depdiagram-generate'))
  continue
 p.write_text(s[:pos]+f'import sys, pathlib; sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1] / {rel!r}))\n'+s[pos:])
# Refresh installed wheel RECORD for packaged templates and rewritten entry points.
records=list(module.parent.glob('kapidox-*.dist-info/RECORD'))
assert len(records)==1,records
record=records[0]
with record.open('w',newline='') as f:
 writer=csv.writer(f)
 for p in sorted(base.rglob('*')):
  if not p.is_file():continue
  relpath=os.path.relpath(p,module.parent)
  if p==record:writer.writerow((relpath,'',''));continue
  data=p.read_bytes()
  sha=base64.urlsafe_b64encode(hashlib.sha256(data).digest()).decode().rstrip('=')
  writer.writerow((relpath,'sha256='+sha,len(data)))
PY
verify_stage "$d";merge_stage "$d$kf"
"$kf/bin/kapidox-generate" --help > "$out/kapidox-smoke.log"
grep -q -- '--doxdatadir' "$out/kapidox-smoke.log"
mkdir "$out/smoke"
cat > "$out/smoke/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.27)
project(KFStage10Smoke LANGUAGES CXX)
find_package(Qt6 6.10.3 EXACT CONFIG REQUIRED COMPONENTS Core Gui Widgets)
find_package(KF6FrameworkIntegration 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6ImageFormats 6.24.1 EXACT CONFIG REQUIRED)
find_package(packagekitqt6 1.1.4 EXACT CONFIG REQUIRED)
find_package(AppStreamQt 1.0.6 EXACT CONFIG REQUIRED)
find_package(PkgConfig REQUIRED)
pkg_check_modules(JXL REQUIRED IMPORTED_TARGET libjxl=0.13.0)
add_executable(smoke smoke.cpp)
target_link_libraries(smoke PRIVATE Qt6::Core Qt6::Gui Qt6::Widgets KF6::Style PK::packagekitqt6 AppStreamQt PkgConfig::JXL)
CMAKE
cat > "$out/smoke/smoke.cpp" <<'CPP'
#include <QApplication>
#include <QBuffer>
#include <QImage>
#include <QImageReader>
#include <QImageWriter>
#include <QColorSpace>
#include <KStyle>
#include <PackageKit/Details>
#include <AppStreamQt/component.h>
#include <jxl/decode.h>
#include <jxl/encode.h>
#include <iostream>
int main(int argc,char **argv) {
 QApplication app(argc,argv);
 if(QString::fromLatin1(qVersion())!="6.10.3" || JxlEncoderVersion()!=13000 || JxlDecoderVersion()!=13000)return 1;
 KStyle style;
 PackageKit::Details details; // local value only, no service calls
 if(!details.packageId().isEmpty())return 2;
 AppStream::Component comp;comp.setId(QStringLiteral("org.example.LocalSmoke"));
 if(comp.id()!=QStringLiteral("org.example.LocalSmoke"))return 3;
 QImage image(16,16,QImage::Format_RGB888);image.setColorSpace(QColorSpace::SRgb);
 for(int y=0;y<16;y++)for(int x=0;x<16;x++)image.setPixelColor(x,y,QColor(x*16,y*16,(x+y)*8));
 QByteArray bytes;QBuffer out(&bytes);out.open(QIODevice::WriteOnly);
 QImageWriter w(&out,"jxl");w.setQuality(100);
 if(!w.write(image)){std::cerr<<w.errorString().toStdString();return 4;}
 out.close();QBuffer input(&bytes);input.open(QIODevice::ReadOnly);
 QImageReader r(&input,"jxl");QImage actual=r.read();
 if(actual.size()!=image.size())return 5;
 for(int y=0;y<16;y++)for(int x=0;x<16;x++)if(actual.pixelColor(x,y)!=image.pixelColor(x,y))return 6;
 std::cout<<"KF6 6.24.1 stage10 native consumer smoke passed; JXL 0.13.0 lossless round-trip, Style, local PackageKit and AppStream objects; Qt 6.10.3\n";
}
CPP
cmake -S "$out/smoke" -B "$out/smoke-build" -G Ninja -DCMAKE_PREFIX_PATH="$kf;$qt;$wl" -DCMAKE_BUILD_RPATH="$kf/lib;$qt/lib;$wl/lib"
cmake --build "$out/smoke-build" --parallel 2
export QT_PLUGIN_PATH="$kf/lib/qt6/plugins:$qt/plugins" QML2_IMPORT_PATH="$kf/lib/qt6/qml:$qt/qml" XDG_DATA_DIRS="$kf/share:/usr/share"
ldd "$out/smoke-build/smoke" | tee "$out/runtime-ldd.log"
mkdir -m700 "$out/smoke-home" "$out/smoke-runtime"
HOME="$out/smoke-home" XDG_RUNTIME_DIR="$out/smoke-runtime" dbus-run-session -- xvfb-run -a env QT_QPA_PLATFORM=xcb QT_QUICK_BACKEND=software "$out/smoke-build/smoke" | tee "$out/runtime-smoke.log"
python3 - "$base$kf" "$kf" "$out" <<'PY'
import pathlib,subprocess,sys,re
base,kf,out=map(pathlib.Path,sys.argv[1:])
q='/opt/switch-plasma6/qt-6.10.3/lib/';k=str(kf)+'/lib/'
found=set()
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
   m=re.search(r'(libQt6\S+|libKF6\S+|libjxl\S+|libAppStreamQt\S+|libappstream\S+|libpackagekitqt6\S+)\s+=>\s+(\S+)',line)
   if m:assert m[2].startswith(q if m[1].startswith('libQt6') else k),(p,line)
  if 'imageformats' in p.parts:
   for n in ('jxl','heif','avif','raw','exr','jp2'):
    if n in p.name.lower():found.add(n)
assert {'jxl','heif','avif','raw','exr','jp2'}<=found,found
PY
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
assert counts.get('kf6-6.24.1',0)>285 and counts.get('qt-6.10.3',0)==317 and counts.get('wayland-1.26.0',0)==5
PYTHON
tar -C / -czf "$out/kf-stage10-combined-payload.tar.gz" opt/switch-plasma6/qt-6.10.3 opt/switch-plasma6/wayland-1.26.0 opt/switch-plasma6/kf6-6.24.1
cp "$source/VERIFIED-KF-STAGE10-SOURCES.json" "$out/"
cp -a "$source/corresponding-source" "$out/"
cp -a "$helpers/corresponding-source/." "$out/corresponding-source/"
cp "$helpers"/*-signature.log "$out/"
