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
previous=$prefix/plasma-device-6.6.7;support=$prefix/gear-support-qt6
cp -a "$base$previous" "$previous";cp -a "$base$support" "$support"
device=$prefix/plasma-spectacle-6.6.7;mkdir "$device"
export PATH="$device/bin:$previous/bin:$support/bin:$PATH" PKG_CONFIG_PATH="$device/lib/pkgconfig:$device/share/pkgconfig:$previous/lib/pkgconfig:$support/lib/pkgconfig:$PKG_CONFIG_PATH" CMAKE_PREFIX_PATH="$device:$previous:$support:$CMAKE_PREFIX_PATH"
export QT_PLUGIN_PATH="$device/lib/qt6/plugins:$previous/lib/qt6/plugins:$support/lib/qt6/plugins:$QT_PLUGIN_PATH" QML2_IMPORT_PATH="$device/lib/qt6/qml:$previous/lib/qt6/qml:$support/lib/qt6/qml:$QML2_IMPORT_PATH" QML_IMPORT_PATH="$device/lib/qt6/qml:$previous/lib/qt6/qml:$support/lib/qt6/qml:$QML_IMPORT_PATH" XDG_DATA_DIRS="$device/share:$previous/share:$support/share:$XDG_DATA_DIRS"
mkdir -m700 "$out/smoke-home" "$out/smoke-runtime"
for m in opencv kquickimageeditor spectacle;do
 b="$out/build-$m";d="$out/stage-$m";mkdir "$d"
 if [[ "$m" == opencv ]];then
  # Only actual required core/imgproc libraries; no bundled proprietary IPP,
  # optional network downloads, GUI/media/DNN/Python modules or foreign binary.
  # Debian DFSG removes bundled protobuf/flatbuffers (DNN/TFLite only) and Carotene HAL.
  # Keep native AArch64 NEON, TBB, Eigen, BLAS, and OpenCL core/imgproc.
  cmake -S "$source/opencv" -B "$b" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$device" -DCMAKE_INSTALL_LIBDIR=lib -DOPENCV_LIB_INSTALL_PATH=lib -DOPENCV_CONFIG_INSTALL_PATH=lib/cmake/opencv4 -DBUILD_SHARED_LIBS=ON -DBUILD_LIST=core,imgproc -DBUILD_TESTS=OFF -DBUILD_PERF_TESTS=OFF -DBUILD_EXAMPLES=OFF -DBUILD_opencv_apps=OFF -DBUILD_JAVA=OFF -DBUILD_opencv_python2=OFF -DBUILD_opencv_python3=OFF -DWITH_IPP=OFF -DWITH_ITT=OFF -DWITH_PROTOBUF=OFF -DBUILD_PROTOBUF=OFF -DWITH_FLATBUFFERS=OFF -DWITH_CAROTENE=OFF -DWITH_TBB=ON -DWITH_EIGEN=ON -DWITH_OPENCL=ON -DOPENCV_ENABLE_NONFREE=OFF -DOPENCV_DOWNLOAD_PATH="$out/opencv-download-cache" -DCMAKE_INSTALL_RPATH="$device/lib" 2>&1 | tee "$out/$m-configure.log"
  grep -E 'To be built:.*core.*imgproc' "$out/$m-configure.log"
  test -z "$(find "$out/opencv-download-cache" -type f ! -name .gitignore -print -quit)"
 else
  ver=6.6.7;extra=()
  if [[ "$m" == kquickimageeditor ]];then ver=0.6.2.1;extra=(-DWITH_OPENCV=ON);fi
  cmake -S "$source/$m-$ver" -B "$b" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$device" \
   -DCMAKE_PREFIX_PATH="$device;$previous;$support;$plasma;$extras;$helpers;$kf;$qt;$wl" -DCMAKE_INSTALL_RPATH="$device/lib;$previous/lib;$support/lib;$plasma/lib;$extras/lib;$helpers/lib;$kf/lib;$qt/lib;$wl/lib" \
   -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF -DCMAKE_INSTALL_LIBDIR=lib -DQT_MAJOR_VERSION=6 -DBUILD_TESTING=OFF -DBUILD_QCH=OFF -DKDE_INSTALL_USE_QT_SYS_PATHS=OFF \
   -DKDE_INSTALL_LIBDIR=lib -DKDE_INSTALL_QTPLUGINDIR=lib/qt6/plugins -DKDE_INSTALL_QMLDIR=lib/qt6/qml -DKDE_INSTALL_SYSCONFDIR=etc -DKDE_INSTALL_AUTOSTARTDIR=etc/xdg/autostart -DKDE_INSTALL_DBUSDIR=share/dbus-1 -DKDE_INSTALL_DBUSSYSTEMSERVICEDIR=share/dbus-1/system-services -DKDE_INSTALL_SYSTEMDUSERUNITDIR=lib/systemd/user -DKDE_INSTALL_DBUSSERVICEDIR=share/dbus-1/services \
   -DOpenCV_DIR="$device/lib/cmake/opencv4" "${extra[@]}" 2>&1 | tee "$out/$m-configure.log"
  grep -E "Qt6(Core)?_DIR:PATH=/opt/switch-plasma6/qt-6.10.3/" "$b/CMakeCache.txt"
  grep -F "OpenCV_DIR" "$b/CMakeCache.txt" |grep -F "$device/lib/cmake/opencv4"
  ! grep -E "Qt5(Core|Gui|Widgets)?_DIR:PATH=/" "$b/CMakeCache.txt"
  if [[ "$m" == kquickimageeditor ]];then grep -Fx 'WITH_OPENCV:BOOL=ON' "$b/CMakeCache.txt";fi
 fi
 cmake --build "$b" --parallel 3 2>&1 | tee "$out/$m-build.log"
 DESTDIR="$d" cmake --install "$b" 2>&1 | tee "$out/$m-install.log"
 # Relocate only absolute symlinks whose targets are already within our
 # private Gear prefix; keep the same target, ensure safe portable tar.
 python3 - "$d" "$device" "$m" "$out" <<'PYINSTALL'
import hashlib,pathlib,sys,os,json
stage,device=map(pathlib.Path,sys.argv[1:3]);m=sys.argv[3];out=pathlib.Path(sys.argv[4]);src=stage/device.relative_to('/')
assert src.is_dir()
files={};links={};converted={}
for p in stage.rglob('*'):
 if p.is_file() or p.is_symlink():assert src in p.parents,p
for p in src.rglob('*'):
 q=device/p.relative_to(src)
 if p.is_symlink():
  target=p.readlink()
  if target.is_absolute():
   assert target.is_relative_to(device),(p,target)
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
 cp -a "$d$device/." "$device/"
 rm -rf "$b" "$d"
done
test -x "$device/bin/spectacle"
test -f "$device/lib/cmake/opencv4/OpenCVConfig.cmake"
test -f "$device/lib/cmake/KQuickImageEditor/KQuickImageEditorConfig.cmake"
mkdir "$out/smoke"
cat > "$out/smoke/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.27)
project(SpectacleNativeSmoke LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 23)
find_package(Qt6 6.10.3 EXACT CONFIG REQUIRED COMPONENTS Core Gui Widgets Quick Qml)
find_package(OpenCV 4.10.0 EXACT CONFIG REQUIRED COMPONENTS core imgproc)
# The exported KQuickImageEditor target publicly links both KF6 Config targets.
find_package(KF6Config 6.24.1 EXACT CONFIG REQUIRED)
find_package(KQuickImageEditor CONFIG REQUIRED)
add_executable(smoke smoke.cpp)
target_include_directories(smoke PRIVATE ${OpenCV_INCLUDE_DIRS})
target_link_libraries(smoke PRIVATE Qt6::Widgets Qt6::Quick KQuickImageEditor ${OpenCV_LIBRARIES})
CMAKE
# KQuickImageEditor exports the same target used by actual Spectacle.
cat > "$out/smoke/smoke.cpp" <<'CPP'
#include <QApplication>
#include <QImage>
#include <QDebug>
#include <KQuickImageEditor/AnnotationDocument>
#include <opencv2/core.hpp>
#include <opencv2/imgproc.hpp>
int main(int argc,char **argv){
 QApplication app(argc,argv);
 if(QString::fromLatin1(qVersion())!="6.10.3")return 1;
 cv::Mat a(16,16,CV_8UC1,cv::Scalar(42)),b;
 cv::resize(a,b,cv::Size(8,8));
 if(b.rows!=8||b.cols!=8||b.at<unsigned char>(2,2)!=42)return 2;
 QImage img(64,48,QImage::Format_ARGB32_Premultiplied);img.fill(Qt::green);
 AnnotationDocument doc;doc.setBaseImage(img);
 auto rendered=doc.renderToImage();
 if(rendered.size()!=img.size()||rendered.pixelColor(20,20)!=QColor(Qt::green))return 3;
 qInfo()<<"Native OpenCV resize and real KQuickImageEditor AnnotationDocument rendered";
 return 0;
}
CPP
cmake -S "$out/smoke" -B "$out/smoke-build" -G Ninja -DCMAKE_PREFIX_PATH="$device;$previous;$support;$plasma;$extras;$helpers;$kf;$qt;$wl" -DCMAKE_BUILD_RPATH="$device/lib;$previous/lib;$support/lib;$plasma/lib;$extras/lib;$helpers/lib;$kf/lib;$qt/lib;$wl/lib" -DOpenCV_DIR="$device/lib/cmake/opencv4"
cmake --build "$out/smoke-build" --parallel 2
cat > "$out/spectacle-smoke.sh" <<'SMOKE'
#!/usr/bin/env bash
set -euo pipefail
device=$1;plasma=$2;out=$3
"$out/smoke-build/smoke" 2>&1 |tee "$out/annotation-smoke.log"
"$device/bin/spectacle" --version |tee "$out/spectacle-version.log";grep -F '6.6.7' "$out/spectacle-version.log"
pids=();trap 'for p in "${pids[@]}";do kill "$p" 2>/dev/null || :;done' EXIT
"$plasma/bin/kwin_x11" --replace > "$out/kwin.log" 2>&1 & pids+=($!)
gdbus wait --session --timeout 20 org.kde.KWin
xmessage -center -title 'Switch screenshot fixture' 'Native screenshot fixture' > "$out/fixture.log" 2>&1 & pids+=($!)
for i in $(seq 1 60);do
 if xdotool search --onlyvisible --name 'Switch screenshot fixture' > "$out/fixture-window.log" 2>/dev/null;then break;fi
 sleep .25
done
test -s "$out/fixture-window.log"
timeout 30 "$device/bin/spectacle" -b -f -n -o "$out/capture.png" > "$out/spectacle-runtime.log" 2>&1
test -s "$out/capture.png"
python3 - "$out/capture.png" <<'PY'
from PIL import Image
import sys
im=Image.open(sys.argv[1]);assert im.size==(1280,720);assert len(im.getcolors(1280*720))>2
print('Native Spectacle captured actual 1280x720 X11 fixture')
PY
echo 'Native Spectacle screenshot and KQuickImageEditor annotation passed' |tee "$out/runtime-smoke.log"
SMOKE
HOME="$out/smoke-home" XDG_CONFIG_HOME="$out/smoke-home/.config" XDG_CACHE_HOME="$out/smoke-home/.cache" XDG_RUNTIME_DIR="$out/smoke-runtime" XDG_CONFIG_DIRS="$device/etc/xdg:$previous/etc/xdg:$plasma/etc/xdg:$kf/etc/xdg:/etc/xdg" XDG_MENU_PREFIX=plasma- XDG_CURRENT_DESKTOP=KDE XDG_SESSION_TYPE=x11 xvfb-run -a -s '-screen 0 1280x720x24 +extension GLX +extension RANDR +extension COMPOSITE' env QT_QPA_PLATFORM=xcb LIBGL_ALWAYS_SOFTWARE=1 dbus-run-session -- bash "$out/spectacle-smoke.sh" "$device" "$plasma" "$out"
python3 - "$base" "$prefix" "$out" <<'PYVERIFY'
import pathlib,sys,hashlib,re,subprocess,json,collections
base,prefix,out=map(pathlib.Path,sys.argv[1:]);base=base/prefix.relative_to('/')
def digest(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
gear=prefix/'plasma-spectacle-6.6.7';pfx=str(prefix)
oldfiles={p.relative_to(base).as_posix():digest(p) for p in base.rglob('*') if p.is_file() and not p.is_symlink()}
oldlinks={p.relative_to(base).as_posix():str(p.readlink()) for p in base.rglob('*') if p.is_symlink()}
afterfiles={p.relative_to(prefix).as_posix():digest(p) for p in prefix.rglob('*') if p.is_file() and not p.is_symlink() and gear not in p.parents}
afterlinks={p.relative_to(prefix).as_posix():str(p.readlink()) for p in prefix.rglob('*') if p.is_symlink() and gear not in p.parents}
assert len(oldfiles)==57701 and len(oldlinks)==24959 and oldfiles==afterfiles and oldlinks==afterlinks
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
  for name,link in re.findall(r'(libQt6\S+|libKF6\S+|libKExiv2Qt6\S+|libPlasmaActivities\S+|libkonsole\S+|libkate\S+|libkerfuffle\S+|libpowerdevil\S+|libplasmanm\S+|libplasma-volume\S+|libQCoro6\S+|libKScreen\S+|libPlasma\S+|libLayerShellQt\S+)\s+=>\s+(\S+)',r):
   if name.startswith('libQt6'):expect=[pfx+'/qt-6.10.3/lib/']
   elif name.startswith(('libKF6BalooWidgets','libKF6KExiv2','libKExiv2Qt6','libkonsole','libkate','libkerfuffle')):expect=[pfx+'/plasma-spectacle-6.6.7/lib/']
   elif name.startswith(('libpowerdevil','libplasmanm','libplasma-volume')):expect=[pfx+'/plasma-spectacle-6.6.7/lib/']
   elif name.startswith(('libPlasma','libKScreen','libKF6Screen','libLayerShellQt')):expect=[pfx+'/plasma-6.6.7/lib/']
   elif name.startswith('libQCoro6'):expect=[pfx+'/plasma-extras-6.6.7/lib/']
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
assert elf>=5
(out/'base-receipt.log').write_text(f'Exact accepted Desktop, Device integration and Gear support inputs; unchanged {len(oldfiles)} files, {len(oldlinks)} links. Spectacle {len(actualfiles)} files, {len(actuallinks)} links, {elf} native ELF; separate per-source ownership manifests.\n')
print('Spectacle files, links, ELF:',len(actualfiles),len(actuallinks),elf)
PYVERIFY
tar -C / -czf "$out/plasma-spectacle-payload.tar.gz" opt/switch-plasma6/plasma-spectacle-6.6.7
cp "$source/VERIFIED-SPECTACLE-SOURCES.json" "$out/"
cp -a "$source/corresponding-source" "$out/"
cp "$source"/*-signature.log "$source/opencv-source-extract.log" "$out/"
cp "$out/smoke/smoke.cpp" "$out/spectacle-smoke.cpp"
