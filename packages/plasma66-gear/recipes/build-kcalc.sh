#!/usr/bin/env bash
# Local candidate artifact only; never installs packages or publishes.
set -euo pipefail
[[ $(uname -m) = aarch64 ]] || { echo "Native AArch64 required" >&2; exit 2; }
. /etc/os-release
[[ "$ID:$VERSION_CODENAME" = ubuntu:noble ]] || { echo 'Ubuntu Noble required' >&2; exit 2; }
[[ $# = 2 ]] || { echo "Usage: $0 VERIFIED_STACK_RECEIPT NEW_WORK_DIRECTORY" >&2; exit 2; }
root=$(cd "$(dirname "$0")/.." && pwd)
receipt=$(realpath "$1")
work=$(realpath -m "$2")
qt=/opt/switch-plasma6/qt-6.10.3
kf=/opt/switch-plasma6/kf6-6.24.0
prefix=/opt/switch-plasma6/gear-25.12.4
# Receipt is deliberately external to this recipe: produced only by reviewed
# Qtbase + Qt modules + KF6 native test stage. File must be supplied by caller.
grep -Fxq 'qt_version=6.10.3' "$receipt"
grep -Fxq 'kf_version=6.24.0' "$receipt"
grep -Fxq 'architecture=arm64' "$receipt"
grep -Fxq 'qt_kf_tests=passed' "$receipt"
[[ -d "$qt" && -d "$kf" && ! -e "$prefix" && ! -e "$work" ]]
mkdir -m 0755 "$work"
cd "$work"
python3 "$root/recipes/fetch-gear-source.py" kcalc "$work"
tar --extract --xz --file=kcalc-25.12.4.tar.xz --no-same-owner --no-same-permissions
unset QT_PLUGIN_PATH QML_IMPORT_PATH QML2_IMPORT_PATH QT_QPA_PLATFORM_PLUGIN_PATH LD_PRELOAD LD_LIBRARY_PATH CMAKE_PREFIX_PATH
export CMAKE_PREFIX_PATH="$qt;$kf"
export PATH="$qt/bin:$kf/bin:$PATH"
# CMake must resolve exact locked Qt and KF versions.
mkdir gate
cat > gate/CMakeLists.txt <<'CMAKE'
cmake_minimum_required(VERSION 3.22)
project(stack_gate LANGUAGES CXX)
find_package(Qt6 6.10.3 EXACT CONFIG REQUIRED COMPONENTS Core Widgets Test Xml)
find_package(ECM 6.24.0 EXACT CONFIG REQUIRED)
find_package(KF6CoreAddons 6.24.0 EXACT CONFIG REQUIRED)
find_package(KF6Crash 6.24.0 EXACT CONFIG REQUIRED)
find_package(KF6ColorScheme 6.24.0 EXACT CONFIG REQUIRED)
find_package(KF6Config 6.24.0 EXACT CONFIG REQUIRED)
find_package(KF6ConfigWidgets 6.24.0 EXACT CONFIG REQUIRED)
find_package(KF6GuiAddons 6.24.0 EXACT CONFIG REQUIRED)
find_package(KF6I18n 6.24.0 EXACT CONFIG REQUIRED)
find_package(KF6IconThemes 6.24.0 EXACT CONFIG REQUIRED)
find_package(KF6Notifications 6.24.0 EXACT CONFIG REQUIRED)
find_package(KF6XmlGui 6.24.0 EXACT CONFIG REQUIRED)
CMAKE
cmake -S gate -B gate-build -DCMAKE_PREFIX_PATH="$CMAKE_PREFIX_PATH"
# Inspect package config origins; no stock Qt6.4/KF5 substitution.
grep -E '^Qt6_DIR:PATH=' gate-build/CMakeCache.txt | grep -F "=$qt/"
grep -E '^KF6CoreAddons_DIR:PATH=' gate-build/CMakeCache.txt | grep -F "=$kf/"
cmake -S kcalc-25.12.4 -B build -G Ninja \
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_PREFIX_PATH="$CMAKE_PREFIX_PATH" \
  -DCMAKE_INSTALL_PREFIX="$prefix" -DCMAKE_INSTALL_RPATH="$qt/lib;$kf/lib;$qt/lib/aarch64-linux-gnu;$kf/lib/aarch64-linux-gnu" \
  -DBUILD_TESTING=ON -DINSTALL_ICONS=ON
cmake --build build --parallel 2
QT_QPA_PLATFORM=offscreen ctest --test-dir build --output-on-failure --no-tests=error | tee tests.log
DESTDIR="$work/stage" cmake --install build
binary="$work/stage$prefix/bin/kcalc"
test -x "$binary"
readelf -h "$binary" | grep -E 'Machine:.*AArch64'
readelf -d "$binary" | grep 'libQt6'
QT_QPA_PLATFORM=offscreen "$binary" --version | tee version.log
grep -F 25.12.4 version.log
# Check actual runtime linker resolution, not just architecture.
ldd "$binary" | tee runtime-linkage.txt
! grep -F 'not found' runtime-linkage.txt
grep -E 'libQt6(Core|Gui|Widgets)\.so' runtime-linkage.txt | grep -F "$qt/"
grep -E 'libKF6CoreAddons\.so' runtime-linkage.txt | grep -F "$kf/"
test ! -e "$prefix" # no installation to actual root
# This is not a DEB or installed product. APK/DEB dependency mapping and full
# source/license compliance review are subsequent gates.
tar -C stage -czf kcalc-25.12.4-noble-arm64-stage.tar.gz .
sha256sum kcalc-25.12.4-noble-arm64-stage.tar.gz kcalc-25.12.4.tar.xz tests.log version.log runtime-linkage.txt > SHA256SUMS
