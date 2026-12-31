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
d="$out/stage-polkit";mkdir "$d"
cmake -S "$source/polkit-qt-1-0.201.1" -B "$out/build-polkit" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$kf" -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_PREFIX_PATH="$kf;$qt;$wl" -DQT_MAJOR_VERSION=6 -DBUILD_EXAMPLES=OFF -DBUILD_TEST=OFF -DCMAKE_INSTALL_RPATH="$kf/lib;$qt/lib;$wl/lib" -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF 2>&1 | tee "$out/polkit-qt-configure.log"
cmake --build "$out/build-polkit" --parallel 2 2>&1 | tee "$out/polkit-qt-build.log"
DESTDIR="$d" cmake --install "$out/build-polkit" 2>&1 | tee "$out/polkit-qt-install.log"
verify_stage "$d";merge_stage "$d$kf";rm -rf "$d" "$out/build-polkit"
pkg-config --modversion polkit-qt6-1 | grep -Fx 0.201.1
# Build QCA with the exact private Qt ABI rather than the Noble Qt 6.4-linked library.
d="$out/stage-qca";mkdir "$d"
cmake -S "$source/qca-2.3.12" -B "$out/build-qca" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$kf" -DCMAKE_PREFIX_PATH="$kf;$qt;$wl" -DBUILD_WITH_QT6=ON -DQCA_INSTALL_IN_QT_PREFIX=OFF -DBUILD_TESTS=OFF -DBUILD_TOOLS=ON -DBUILD_PLUGINS=auto -DWITH_ossl_PLUGIN=yes -DWITH_cyrus-sasl_PLUGIN=yes -DWITH_gcrypt_PLUGIN=yes -DQCA_PLUGINS_INSTALL_DIR="$kf/lib/qt6/plugins" -DCMAKE_INSTALL_RPATH="$kf/lib;$qt/lib;$wl/lib" -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF 2>&1 | tee "$out/qca-configure.log"
cmake --build "$out/build-qca" --parallel 2 2>&1 | tee "$out/qca-build.log"
DESTDIR="$d" cmake --install "$out/build-qca" 2>&1 | tee "$out/qca-install.log"
verify_stage "$d";merge_stage "$d$kf";rm -rf "$d" "$out/build-qca"
# Upstream QCA 2.3.12 deliberately omits qca2.pc for Qt6. Verify the
# exported CMake target, exact package version, and private shared-library path.
mkdir "$out/qca-cmake-check"
cat > "$out/qca-cmake-check/CMakeLists.txt" <<'CMAKE_QCA'
cmake_minimum_required(VERSION 3.27)
project(QcaPrivateCheck LANGUAGES CXX)
find_package(Qt6 6.10.3 EXACT CONFIG REQUIRED COMPONENTS Core)
find_package(Qca-qt6 2.3.12 EXACT CONFIG REQUIRED PATHS "${PRIVATE_KF}/lib/cmake/Qca-qt6" NO_DEFAULT_PATH)
if(NOT Qca_LIBRARY STREQUAL "qca-qt6" OR NOT TARGET qca-qt6)
  message(FATAL_ERROR "Missing native QCA Qt6 target")
endif()
get_target_property(qca_path qca-qt6 IMPORTED_LOCATION_RELEASE)
if(NOT qca_path STREQUAL "${PRIVATE_KF}/lib/libqca-qt6.so.2.3.12")
  message(FATAL_ERROR "Unexpected QCA shared-library path: ${qca_path}")
endif()
message(STATUS "Verified QCA 2.3.12 private CMake target: ${qca_path}")
CMAKE_QCA
cmake -S "$out/qca-cmake-check" -B "$out/qca-cmake-check-build" -G Ninja -DCMAKE_PREFIX_PATH="$kf;$qt;$wl" -DPRIVATE_KF="$kf" 2>&1 | tee "$out/qca-cmake-check.log"
test -f "$kf/lib/qt6/plugins/crypto/libqca-ossl.so"
ldd "$kf/lib/libqca-qt6.so" | tee "$out/qca-core-ldd.log"
ldd "$kf/lib/qt6/plugins/crypto/libqca-ossl.so" | tee "$out/qca-ossl-ldd.log"
for log in "$out/qca-core-ldd.log" "$out/qca-ossl-ldd.log"; do
  ! grep -F 'not found' "$log"
  awk -v prefix="$qt/lib/" '/libQt6.* =>/ {if (index($3,prefix)!=1) {print "Unexpected Qt library: "$0;bad=1}} END{exit bad}' "$log"
done
for m in kauth kconfigwidgets kiconthemes kjobwidgets kded kxmlgui qqc2-desktop-style kwallet knewstuff ksvg;do
  b="$out/build-$m";d="$out/stage-$m";mkdir "$d";extra=()
  case "$m" in
    kauth) extra=(-DKAUTH_BACKEND_NAME=POLKITQT6-1 -DKAUTH_BUILD_CODEGENERATOR_ONLY=OFF);;
    kconfigwidgets) extra=(-DUSE_DBUS=ON);;
    kiconthemes) extra=(-DUSE_DBUS=ON -DKICONTHEMES_USE_QTQUICK=ON -DUSE_BreezeIcons=ON);;
    kjobwidgets) extra=(-DUSE_DBUS=ON -DWITH_X11=ON -DBUILD_PYTHON_BINDINGS=OFF);;
    kxmlgui) extra=(-DUSE_DBUS=ON -DFORCE_DISABLE_KGLOBALACCEL=OFF -DBUILD_PYTHON_BINDINGS=OFF);;
    qqc2-desktop-style) extra=(-DUSE_DBUS=ON);;
    kwallet) extra=(-DBUILD_KSECRETD=ON -DBUILD_KWALLETD=ON -DBUILD_KWALLET_QUERY=ON -DWITH_X11=ON -DQca-qt6_DIR="$kf/lib/cmake/Qca-qt6");;
    ksvg) extra=(-DBUILD_TOOLS=ON);;
  esac
  cmake -S "$source/$m-6.24.1" -B "$b" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$kf" -DCMAKE_PREFIX_PATH="$kf;$qt;$wl" \
    -DQT_MAJOR_VERSION=6 -DBUILD_TESTING=OFF -DBUILD_QCH=OFF -DKDE_INSTALL_USE_QT_SYS_PATHS=OFF \
    -DKDE_INSTALL_LIBDIR=lib -DKDE_INSTALL_QTPLUGINDIR=lib/qt6/plugins -DKDE_INSTALL_QMLDIR=lib/qt6/qml \
    -DKDE_INSTALL_SYSTEMDUSERUNITDIR=lib/systemd/user -DKDE_INSTALL_DBUSSERVICEDIR=share/dbus-1/services \
    -DCMAKE_INSTALL_RPATH="$kf/lib;$qt/lib;$wl/lib" -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF "${extra[@]}" \
    2>&1 | tee "$out/$m-configure.log"
  if [[ $m == kauth ]]; then grep -F 'Building PolkitQt6-1 KAuth backend' "$out/$m-configure.log"; ! grep -F 'Building Fake KAuth backend' "$out/$m-configure.log"; fi
  cmake --build "$b" --parallel 2 2>&1 | tee "$out/$m-build.log"
  DESTDIR="$d" cmake --install "$b" 2>&1 | tee "$out/$m-install.log"
  verify_stage "$d";merge_stage "$d$kf";rm -rf "$b" "$d"
done
auth_plugin="$(find "$kf/lib" -type f -path '*/kauth/backend/*' -name '*.so' -print -quit)"
test -n "$auth_plugin"
ldd "$auth_plugin" | tee "$out/kauth-backend-ldd.log"
grep -F 'libpolkit-qt6-core-1.so' "$out/kauth-backend-ldd.log"
! grep -F 'not found' "$out/kauth-backend-ldd.log"
mkdir "$out/smoke"
cat > "$out/smoke/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.27)
project(KFStage7Smoke LANGUAGES CXX)
find_package(Qt6 6.10.3 EXACT CONFIG REQUIRED COMPONENTS Core Gui Widgets Qml Quick QuickControls2)
find_package(PolkitQt6-1 0.201.1 EXACT CONFIG REQUIRED)
find_package(KF6Auth 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6ConfigWidgets 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6IconThemes 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6JobWidgets 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6KDED 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6XmlGui 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6QQC2DesktopStyle 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6Wallet 6.24.1 EXACT CONFIG REQUIRED)
find_package(Qca-qt6 2.3.12 EXACT REQUIRED CONFIG)
find_package(KF6NewStuffCore 6.24.1 EXACT CONFIG REQUIRED)
find_package(KF6Svg 6.24.1 EXACT CONFIG REQUIRED)
add_executable(smoke smoke.cpp)
target_link_libraries(smoke PRIVATE Qt6::Core Qt6::Gui Qt6::Widgets Qt6::Qml Qt6::Quick Qt6::QuickControls2 PolkitQt6-1::Core KF6::AuthCore KF6::ConfigWidgets KF6::IconThemes KF6::JobWidgets KF6::XmlGui KF6::Wallet KF6::NewStuffCore KF6::Svg ${Qca_LIBRARY})
CMAKE
cat > "$out/smoke/smoke.cpp" <<'CPP'
#include <QApplication>
#include <QQuickStyle>
#include <QQmlEngine>
#include <QQmlComponent>
#include <QScopedPointer>
#include <polkitqt1-identity.h>
#include <KAuth/Action>
#include <KStandardAction>
#include <KIconTheme>
#include <KDialogJobUiDelegate>
#include <KXmlGuiWindow>
#include <KWallet>
#include <QtCrypto>
#include <KNSCore/Entry>
#include <KSvg/Svg>
#include <iostream>
#include <unistd.h>
int main(int argc,char **argv) {
 QApplication app(argc,argv);
 if(QString::fromLatin1(qVersion())!="6.10.3")return 1;
 PolkitQt1::UnixUserIdentity id(getuid());if(!id.isValid())return 2;
 KAuth::Action act; // No authorize, execute or helper invocation.
 if(KStandardAction::name(KStandardAction::Open).isEmpty())return 3;
 KIconTheme::initTheme();if(KIconTheme::defaultThemeName().isEmpty())return 4;
 KXmlGuiWindow win;KDialogJobUiDelegate delegate;delegate.setWindow(&win);if(delegate.window()!=&win)return 5;
 QCA::Initializer crypto;
 if(!QCA::isSupported("sha256",QStringLiteral("qca-ossl")))return 9;
 QCA::Hash hash(QStringLiteral("sha256"),QStringLiteral("qca-ossl"));
 if(hash.hashToString(QCA::MemoryRegion(QByteArrayLiteral("abc")))!=QStringLiteral("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"))return 10;
 if(KWallet::Wallet::LocalWallet().isEmpty())return 6; // Name only, no wallet opening.
 KNSCore::Entry entry;entry.setName(QStringLiteral("test"));if(entry.name()!="test")return 7;
 KSvg::Svg svg;
 QQuickStyle::setStyle(QStringLiteral("org.kde.desktop"));
 QQmlEngine engine;QQmlComponent qml(&engine);
 qml.setData("import QtQuick\nimport QtQuick.Controls\nButton {text: \"Test\"}",QUrl());
 QScopedPointer<QObject> obj(qml.create());if(!obj){std::cerr<<qml.errorString().toStdString();return 8;}
 std::cout<<"KF6 6.24.1 stage7 native consumer smoke passed; Qt 6.10.3; real Qt6 PolicyKit backend and ten frameworks\n";
}
CPP
cmake -S "$out/smoke" -B "$out/smoke-build" -G Ninja -DCMAKE_PREFIX_PATH="$kf;$qt;$wl" -DCMAKE_BUILD_RPATH="$kf/lib;$qt/lib;$wl/lib"
cmake --build "$out/smoke-build" --parallel 2
export QT_PLUGIN_PATH="$kf/lib/qt6/plugins:$qt/plugins" QML2_IMPORT_PATH="$kf/lib/qt6/qml:$qt/qml" XDG_DATA_DIRS="$kf/share:/usr/share"
ldd "$out/smoke-build/smoke" | tee "$out/runtime-ldd.log"
! grep -q 'not found' "$out/runtime-ldd.log"
grep -E "libqca-qt6.so.* => $kf/lib/" "$out/runtime-ldd.log"
# QCA and every Qt 6 runtime library must resolve to our private SDK.
awk -v prefix="$qt/lib/" '/libQt6.* =>/ {if (index($3,prefix)!=1) {print "Unexpected Qt library: "$0;bad=1}} END{exit bad}' "$out/runtime-ldd.log"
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
assert counts.get('kf6-6.24.1',0)>135 and sum(counts.values())>441
PYTHON
tar -C / -czf "$out/kf-stage7-combined-payload.tar.gz" opt/switch-plasma6/qt-6.10.3 opt/switch-plasma6/wayland-1.26.0 opt/switch-plasma6/kf6-6.24.1
cp "$source/VERIFIED-KF-STAGE7-SOURCES.json" "$out/"
cp -a "$source/corresponding-source" "$out/"
cp "$source/VERIFIED-POLKIT-SOURCE.json" "$out/"
cp "$source/VERIFIED-QCA-SOURCE.json" "$out/"
