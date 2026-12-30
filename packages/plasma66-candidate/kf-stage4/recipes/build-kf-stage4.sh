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
for m in breeze-icons kirigami syntax-highlighting kcompletion kcontacts kpty kunitconversion syndication kbookmarks kdoctools;do
  b="$out/build-$m";d="$out/stage-$m";mkdir "$d"
  extra=()
  case "$m" in
    breeze-icons) extra=(-DWITH_ICON_GENERATION=ON -DSKIP_INSTALL_ICONS=OFF -DWITH_ICONS_LIBRARY=ON -DPython_EXECUTABLE=/usr/bin/python3);;
    kirigami) extra=(-DDESKTOP_ENABLED=ON -DUSE_DBUS=ON);;
    syntax-highlighting) extra=(-DKSYNTAXHIGHLIGHTING_USE_GUI=ON -DPython_EXECUTABLE=/usr/bin/python3);;
    kunitconversion) extra=(-DBUILD_PYTHON_BINDINGS=OFF);;
    kcontacts) extra=(-DUSE_QML=ON);;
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
project(KFStage4Smoke LANGUAGES CXX)
find_package(Qt6 6.10.3 EXACT CONFIG REQUIRED COMPONENTS Core Widgets DBus Qml Quick)
find_package(ECM 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6BreezeIcons 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6Kirigami 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6SyntaxHighlighting 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6Completion 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6Contacts 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6Pty 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6UnitConversion 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6Syndication 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6Bookmarks 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6DocTools 6.24.1 EXACT CONFIG REQUIRED)
add_executable(smoke smoke.cpp)
target_link_libraries(smoke PRIVATE Qt6::Core Qt6::Widgets Qt6::DBus Qt6::Qml Qt6::Quick KF6::BreezeIcons KF6::SyntaxHighlighting KF6::Completion KF6::Contacts KF6::Pty KF6::UnitConversion KF6::Syndication KF6::Bookmarks)
CMAKE
cat > "$out/smoke/smoke.cpp" <<'CPP'
#include <QApplication>
#include <QIcon>
#include <QQmlEngine>
#include <QQmlComponent>
#include <BreezeIcons>
#include <KSyntaxHighlighting/Repository>
#include <KSyntaxHighlighting/Definition>
#include <KCompletion>
#include <KContacts/Addressee>
#include <KPty>
#include <KUnitConversion/Converter>
#include <KUnitConversion/Value>
#include <Syndication/Global>
#include <Syndication/Feed>
#include <Syndication/DocumentSource>
#include <KBookmark>
#include <memory>
#include <cmath>
#include <iostream>
int main(int argc,char **argv){
 QApplication app(argc,argv);
 if(QString::fromLatin1(qVersion())!="6.10.3")return 1;
 BreezeIcons::initIcons();QIcon::setThemeName(QStringLiteral("breeze"));if(!QIcon::hasThemeIcon(QStringLiteral("document-open")))return 2;
 KSyntaxHighlighting::Repository syntax;if(!syntax.definitionForName(QStringLiteral("C++")).isValid())return 3;
 KCompletion completion;completion.addItem(QStringLiteral("native"));if(completion.makeCompletion(QStringLiteral("nat"))!=QStringLiteral("native"))return 4;
 KContacts::Addressee contact;contact.setFormattedName(QStringLiteral("native"));if(contact.formattedName()!=QStringLiteral("native"))return 5;
 KPty pty;if(!pty.open()||pty.masterFd()<0)return 6;
 KUnitConversion::Converter conv;auto v=conv.convert(KUnitConversion::Value(1.0,KUnitConversion::Kilometer),KUnitConversion::Meter);if(!v.isValid()||std::abs(v.number()-1000)>0.01)return 7;
 Syndication::DocumentSource src(QByteArray("<rss version='2.0'><channel><title>native</title><link>https://example.invalid</link><description>test</description></channel></rss>"),QStringLiteral("https://example.invalid/rss"));
 auto feed=Syndication::parse(src);if(!feed||feed->title()!=QStringLiteral("native"))return 8;
 KBookmark b;if(!b.isNull())return 9;
 QQmlEngine qml;QQmlComponent comp(&qml);comp.setData("import QtQuick\nimport org.kde.kirigami as Kirigami\nKirigami.Heading { text: \"native\" }",QUrl());
 std::unique_ptr<QObject> obj(comp.create());if(!obj){std::cerr<<comp.errorString().toStdString();return 10;}
 std::cout<<"KF6 6.24.1 stage4 native consumer smoke passed: ten modules with Qt 6.10.3\n";
 return 0;
}
CPP
cmake -S "$out/smoke" -B "$out/smoke-build" -G Ninja -DCMAKE_PREFIX_PATH="$kf;$qt;$wl"
cmake --build "$out/smoke-build" --parallel 2
QT_PLUGIN_PATH="$kf/lib/qt6/plugins" QML_IMPORT_PATH="$kf/lib/qt6/qml" XDG_DATA_DIRS="$kf/share:/usr/local/share:/usr/share" QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software dbus-run-session -- "$out/smoke-build/smoke" | tee "$out/runtime-smoke.log"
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
assert counts.get('kf6-6.24.1',0)>60 and sum(counts.values())>366
PY
tar -C / -czf "$out/kf-stage4-combined-payload.tar.gz" opt/switch-plasma6/qt-6.10.3 opt/switch-plasma6/wayland-1.26.0 opt/switch-plasma6/kf6-6.24.1
cp "$source/VERIFIED-KF-STAGE4-SOURCES.json" "$out/"
cp -a "$source/corresponding-source" "$out/"
