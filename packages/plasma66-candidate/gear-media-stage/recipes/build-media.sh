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
cp -a "$base$qt" "$qt";cp -a "$base$wl" "$wl";cp -a "$base$kf" "$kf";cp -a "$base$plasma" "$plasma";cp -a "$base$helpers" "$helpers";cp -a "$base$extras" "$extras";gearbase=$prefix/gear-25.12.4;filebase=$prefix/gear-file-manager-25.12.4;support=$prefix/gear-support-qt6;for x in "$gearbase" "$filebase" "$support";do cp -a "$base$x" "$x";done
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
gear=$prefix/gear-media-25.12.4;mkdir "$gear"
export PATH="$gear/bin:$gearbase/bin:$filebase/bin:$support/bin:$PATH"
export PKG_CONFIG_PATH="$gear/lib/pkgconfig:$gear/share/pkgconfig:$gearbase/lib/pkgconfig:$gearbase/share/pkgconfig:$filebase/lib/pkgconfig:$filebase/share/pkgconfig:$support/lib/pkgconfig:$support/share/pkgconfig:$PKG_CONFIG_PATH"
export CMAKE_PREFIX_PATH="$gear:$gearbase:$filebase:$support:$CMAKE_PREFIX_PATH"
export QT_PLUGIN_PATH="$gear/lib/qt6/plugins:$gearbase/lib/qt6/plugins:$filebase/lib/qt6/plugins:$support/lib/qt6/plugins:$QT_PLUGIN_PATH" QML2_IMPORT_PATH="$gear/lib/qt6/qml:$gearbase/lib/qt6/qml:$filebase/lib/qt6/qml:$support/lib/qt6/qml:$QML2_IMPORT_PATH" QML_IMPORT_PATH="$gear/lib/qt6/qml:$gearbase/lib/qt6/qml:$filebase/lib/qt6/qml:$support/lib/qt6/qml:$QML_IMPORT_PATH" XDG_DATA_DIRS="$gear/share:$gearbase/share:$filebase/share:$support/share:$XDG_DATA_DIRS"
mkdir -m700 "$out/smoke-home" "$out/smoke-runtime"
for m in kio-extras gwenview okular;do
 b="$out/build-$m";d="$out/stage-$m";mkdir "$d"
 extra=()
 case "$m" in
  kio-extras) extra=(-DBUILD_KCMS=ON -DBUILD_ACTIVITIES=ON -DUSE_DBUS=ON -DWITH_LIBPROXY=ON -DBUILD_DOC=ON);;
  gwenview) extra=(-DGWENVIEW_IMAGEANNOTATOR=ON -DGWENVIEW_SEMANTICINFO_BACKEND=Baloo -DWITHOUT_X11=OFF -DGWENVIEW_NO_WAYLAND_GESTURES=OFF);;
  okular) extra=(-DOKULAR_UI=desktop -DUSE_DBUS=ON);;
 esac
 cmake -S "$source/$m-25.12.4" -B "$b" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$gear" \
  -DCMAKE_PREFIX_PATH="$gear;$gearbase;$filebase;$support;$plasma;$extras;$helpers;$kf;$qt;$wl" -DCMAKE_INSTALL_RPATH="$gear/lib;$gearbase/lib;$filebase/lib;$support/lib;$plasma/lib;$extras/lib;$helpers/lib;$kf/lib;$qt/lib;$wl/lib" \
  -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF -DCMAKE_INSTALL_LIBDIR=lib \
  -DQT_MAJOR_VERSION=6 -DBUILD_TESTING=OFF -DBUILD_QCH=OFF -DKDE_INSTALL_USE_QT_SYS_PATHS=OFF \
  -DKDE_INSTALL_LIBDIR=lib -DKDE_INSTALL_QTPLUGINDIR=lib/qt6/plugins -DKDE_INSTALL_QMLDIR=lib/qt6/qml \
  -DKDE_INSTALL_SYSCONFDIR=etc -DKDE_INSTALL_AUTOSTARTDIR=etc/xdg/autostart -DKDE_INSTALL_DBUSDIR=share/dbus-1 -DKDE_INSTALL_DBUSSYSTEMSERVICEDIR=share/dbus-1/system-services -DKDE_INSTALL_SYSTEMDUSERUNITDIR=lib/systemd/user -DKDE_INSTALL_DBUSSERVICEDIR=share/dbus-1/services \
  "${extra[@]}" 2>&1 | tee "$out/$m-configure.log"
 grep -E "Qt6(Core)?_DIR:PATH=/opt/switch-plasma6/qt-6.10.3/" "$b/CMakeCache.txt"
 ! grep -E "Qt5(Core|Gui|Widgets)?_DIR:PATH=/" "$b/CMakeCache.txt"
 if [[ "$m" == gwenview ]];then grep -Fx "GWENVIEW_IMAGEANNOTATOR:BOOL=ON" "$b/CMakeCache.txt";grep -E "kImageAnnotator-Qt6_DIR:PATH=/opt/switch-plasma6/gear-support-qt6/" "$b/CMakeCache.txt";fi
 cmake --build "$b" --parallel 3 2>&1 | tee "$out/$m-build.log"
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
for worker in kio_smb kio_sftp kio_mtp kio_afc kio_nfs kio_archive kio_thumbnail;do
 find "$gear/lib/qt6/plugins/kf6/kio" -maxdepth 1 -name "$worker.so" -type f |grep -F "$worker.so"
done
test -x "$gear/bin/gwenview";test -x "$gear/bin/okular"
test -f "$gear/lib/cmake/KioArchive6/KioArchive6Config.cmake"
mkdir "$out/smoke"
cat > "$out/smoke/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.27)
project(ArchiveWorkerSmoke LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 23)
find_package(Qt6 6.10.3 EXACT CONFIG REQUIRED COMPONENTS Core Gui Widgets)
find_package(KF6KIO 6.24.1 EXACT CONFIG REQUIRED)
add_executable(smoke smoke.cpp)
target_link_libraries(smoke PRIVATE Qt6::Widgets KF6::KIOCore KF6::KIOWidgets)
CMAKE
cat > "$out/smoke/smoke.cpp" <<'CPP'
#include <QApplication>
#include <QUrl>
#include <QDebug>
#include <KIO/ListJob>
#include <KIO/UDSEntry>
#include <KIO/Global>
int main(int argc,char **argv){
 QApplication app(argc,argv);
 if(argc!=2||QString::fromLatin1(qVersion())!="6.10.3")return 1;
 auto *job=KIO::listDir(QUrl(QString::fromLocal8Bit(argv[1])),KIO::HideProgressInfo);
 bool seen=false;
 QObject::connect(job,&KIO::ListJob::entries,&app,[&](KIO::Job *,const KIO::UDSEntryList &entries){
  for (const auto &entry:entries) if(entry.stringValue(KIO::UDSEntry::UDS_NAME)==QStringLiteral("fixture.txt"))seen=true;
 });
 if(!job->exec()||!seen){qCritical()<<"Native archive list failed"<<seen;return 2;}
 qInfo()<<"Native KIO archive worker listed actual fixture.txt";return 0;
}
CPP
cmake -S "$out/smoke" -B "$out/smoke-build" -G Ninja -DCMAKE_PREFIX_PATH="$gear;$gearbase;$filebase;$support;$plasma;$extras;$helpers;$kf;$qt;$wl" -DCMAKE_BUILD_RPATH="$gear/lib;$gearbase/lib;$filebase/lib;$support/lib;$plasma/lib;$extras/lib;$helpers/lib;$kf/lib;$qt/lib;$wl/lib"
cmake --build "$out/smoke-build" --parallel 2
python3 - "$out" <<'PY'
import pathlib,sys,zipfile,struct,zlib
p=pathlib.Path(sys.argv[1])
with zipfile.ZipFile(p/'archive-fixture.zip','w') as z:z.writestr('fixture.txt','Native archive fixture\n')
def chunk(tag,data):
 return struct.pack('>I',len(data))+tag+data+struct.pack('>I',zlib.crc32(tag+data)&0xffffffff)
w,h=320,200;pix=b''.join(b'\0'+bytes([40,160,210])*w for _ in range(h))
(p/'SwitchGwenviewFixture.png').write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',w,h,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(pix))+chunk(b'IEND',b''))
txt=b'BT /F1 24 Tf 60 140 Td (Switch Native PDF) Tj ET'
objs=[b'<< /Type /Catalog /Pages 2 0 R >>',b'<< /Type /Pages /Kids [3 0 R] /Count 1 >>',b'<< /Type /Page /Parent 2 0 R /MediaBox [0 0 400 200] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>',b'<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',b'<< /Length '+str(len(txt)).encode()+b' >>\nstream\n'+txt+b'\nendstream']
data=b'%PDF-1.4\n';offsets=[0]
for i,obj in enumerate(objs,1):offsets.append(len(data));data+=str(i).encode()+b' 0 obj\n'+obj+b'\nendobj\n'
start=len(data);data+=b'xref\n0 6\n0000000000 65535 f \n'+b''.join(f'{o:010} 00000 n \n'.encode() for o in offsets[1:])+b'trailer\n<< /Size 6 /Root 1 0 R >>\nstartxref\n'+str(start).encode()+b'\n%%EOF\n'
(p/'SwitchOkularFixture.pdf').write_bytes(data)
PY
cat > "$out/media-smoke.sh" <<'SMOKE'
#!/usr/bin/env bash
set -euo pipefail
gear=$1;out=$2
"$gear/bin/gwenview" --version | tee "$out/gwenview-version.log"
"$gear/bin/okular" --version | tee "$out/okular-version.log"
grep -F '25.12.4' "$out/gwenview-version.log";grep -F '25.12.4' "$out/okular-version.log"
timeout 35 "$out/smoke-build/smoke" "zip:$out/archive-fixture.zip/" 2>&1 | tee "$out/archive-worker.log"
pids=();trap 'for p in "${pids[@]}";do kill "$p" 2>/dev/null || :;done' EXIT
"$gear/bin/gwenview" "$out/SwitchGwenviewFixture.png" > "$out/gwenview-runtime.log" 2>&1 & app=$!;pids+=($app)
for i in $(seq 1 100);do
 kill -0 "$app"
 if xdotool search --onlyvisible --name SwitchGwenviewFixture > "$out/gwenview-window.log" 2>/dev/null;then break;fi
 sleep .2
done
test -s "$out/gwenview-window.log";kill -0 "$app"
"$gear/bin/okular" "$out/SwitchOkularFixture.pdf" > "$out/okular-runtime.log" 2>&1 & pdf=$!;pids+=($pdf)
for i in $(seq 1 100);do
 kill -0 "$pdf"
 if xdotool search --onlyvisible --name SwitchOkularFixture > "$out/okular-window.log" 2>/dev/null;then break;fi
 sleep .2
done
test -s "$out/okular-window.log";kill -0 "$pdf"
echo 'Native KIO archive worker listed fixture, Gwenview opened image and Okular opened PDF in visible X11 windows' | tee "$out/runtime-smoke.log"
SMOKE
HOME="$out/smoke-home" XDG_CONFIG_HOME="$out/smoke-home/.config" XDG_CACHE_HOME="$out/smoke-home/.cache" XDG_RUNTIME_DIR="$out/smoke-runtime" XDG_CONFIG_DIRS="$gear/etc/xdg:$gearbase/etc/xdg:$filebase/etc/xdg:$support/etc/xdg:$plasma/etc/xdg:$kf/etc/xdg:/etc/xdg" XDG_MENU_PREFIX=plasma- XDG_CURRENT_DESKTOP=KDE XDG_SESSION_TYPE=x11 xvfb-run -a env QT_QPA_PLATFORM=xcb LIBGL_ALWAYS_SOFTWARE=1 dbus-run-session -- bash "$out/media-smoke.sh" "$gear" "$out"
python3 - "$base" "$prefix" "$out" <<'PYVERIFY'
import pathlib,sys,hashlib,re,subprocess,json,collections
base,prefix,out=map(pathlib.Path,sys.argv[1:]);base=base/prefix.relative_to('/')
def digest(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
gear=prefix/'gear-media-25.12.4';pfx=str(prefix)
oldfiles={p.relative_to(base).as_posix():digest(p) for p in base.rglob('*') if p.is_file() and not p.is_symlink()}
oldlinks={p.relative_to(base).as_posix():str(p.readlink()) for p in base.rglob('*') if p.is_symlink()}
afterfiles={p.relative_to(prefix).as_posix():digest(p) for p in prefix.rglob('*') if p.is_file() and not p.is_symlink() and gear not in p.parents}
afterlinks={p.relative_to(prefix).as_posix():str(p.readlink()) for p in prefix.rglob('*') if p.is_symlink() and gear not in p.parents}
assert len(oldfiles)==58884 and len(oldlinks)==24970 and oldfiles==afterfiles and oldlinks==afterlinks # input manifests independently authenticated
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
  for name,link in re.findall(r'(libQt6\S+|libKF6\S+|libKExiv2Qt6\S+|libPlasmaActivities\S+|libkonsole\S+|libkate\S+|libkerfuffle\S+|libkioarchive\S+|libgwenview\S+|libOkular\S+|libokular\S+|libKDcraw\S+|libqmobipocket\S+|libkColorPicker\S+|libkImageAnnotator\S+|libphonon4qt6\S+|libKDSoap\S+|libkdsoap\S+|libQCoro6\S+)\s+=>\s+(\S+)',r):
   if name.startswith('libQt6'):expect=[pfx+'/qt-6.10.3/lib/']
   elif name.startswith(('libKF6BalooWidgets','libKF6KExiv2','libKExiv2Qt6','libkonsole','libkate','libkerfuffle')):expect=[pfx+'/gear-25.12.4/lib/']
   elif name.startswith(('libKDcraw','libqmobipocket')):expect=[pfx+'/gear-file-manager-25.12.4/lib/']
   elif name.startswith(('libkColorPicker','libkImageAnnotator','libphonon4qt6','libKDSoap','libkdsoap')):expect=[pfx+'/gear-support-qt6/lib/']
   elif name.startswith(('libkioarchive','libgwenview','libOkular','libokular')):expect=[pfx+'/gear-media-25.12.4/lib/']
   elif name.startswith('libQCoro6'):expect=[pfx+'/plasma-extras-6.6.7/lib/']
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
assert elf>=15
(out/'base-receipt.log').write_text(f'Authenticated Desktop, Gear foundation, File Manager and Qt6 support inputs; unchanged {len(oldfiles)} files, {len(oldlinks)} links. Gear {len(actualfiles)} files, {len(actuallinks)} links, {elf} native ELF; separate per-source ownership manifests.\n')
print('Gear files, links, ELF:',len(actualfiles),len(actuallinks),elf)
PYVERIFY
tar -C / -czf "$out/gear-media-payload.tar.gz" opt/switch-plasma6/gear-media-25.12.4
cp "$source/VERIFIED-GEAR-MEDIA-SOURCES.json" "$out/"
cp -a "$source/corresponding-source" "$out/"
cp "$source"/*-signature.log "$out/"
cp "$out/smoke/smoke.cpp" "$out/archive-worker-smoke.cpp"
