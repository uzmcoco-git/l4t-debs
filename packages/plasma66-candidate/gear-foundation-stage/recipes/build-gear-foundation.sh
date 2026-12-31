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
gear=$prefix/gear-25.12.4;mkdir "$gear"
export PATH="$gear/bin:$PATH" PKG_CONFIG_PATH="$gear/lib/pkgconfig:$gear/share/pkgconfig:$PKG_CONFIG_PATH" CMAKE_PREFIX_PATH="$gear:$CMAKE_PREFIX_PATH"
export QT_PLUGIN_PATH="$gear/lib/qt6/plugins:$QT_PLUGIN_PATH" QML2_IMPORT_PATH="$gear/lib/qt6/qml:$QML2_IMPORT_PATH" QML_IMPORT_PATH="$gear/lib/qt6/qml:$QML_IMPORT_PATH" XDG_DATA_DIRS="$gear/share:$XDG_DATA_DIRS"
mkdir -m700 "$out/smoke-home" "$out/smoke-runtime"
for m in libkexiv2 baloo-widgets kcalc konsole kate ark;do
 b="$out/build-$m";d="$out/stage-$m";mkdir "$d"
 extra=()
 case "$m" in
  kcalc) extra=(-DBUILD_TESTING=ON -DINSTALL_ICONS=ON);;
  konsole) extra=(-DWITH_X11=ON -DUSE_DBUS=ON -DINSTALL_ICONS=ON -DENABLE_PLUGIN_SSHMANAGER=ON -DENABLE_PLUGIN_QUICKCOMMANDS=ON);;
  kate) extra=(-DENABLE_PCH=ON);;
  ark) extra=(-DBUILD_DOC=ON);;
 esac
 cmake -S "$source/$m-25.12.4" -B "$b" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$gear" \
  -DCMAKE_PREFIX_PATH="$gear;$plasma;$extras;$helpers;$kf;$qt;$wl" -DCMAKE_INSTALL_RPATH="$gear/lib;$plasma/lib;$extras/lib;$helpers/lib;$kf/lib;$qt/lib;$wl/lib" \
  -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF -DCMAKE_INSTALL_LIBDIR=lib \
  -DQT_MAJOR_VERSION=6 -DBUILD_TESTING=OFF -DBUILD_QCH=OFF -DKDE_INSTALL_USE_QT_SYS_PATHS=OFF \
  -DKDE_INSTALL_LIBDIR=lib -DKDE_INSTALL_QTPLUGINDIR=lib/qt6/plugins -DKDE_INSTALL_QMLDIR=lib/qt6/qml \
  -DKDE_INSTALL_SYSCONFDIR=etc -DKDE_INSTALL_AUTOSTARTDIR=etc/xdg/autostart -DKDE_INSTALL_DBUSDIR=share/dbus-1 -DKDE_INSTALL_DBUSSYSTEMSERVICEDIR=share/dbus-1/system-services -DKDE_INSTALL_SYSTEMDUSERUNITDIR=lib/systemd/user -DKDE_INSTALL_DBUSSERVICEDIR=share/dbus-1/services \
  "${extra[@]}" 2>&1 | tee "$out/$m-configure.log"
 grep -E "Qt6_DIR:PATH=/opt/switch-plasma6/qt-6.10.3/" "$b/CMakeCache.txt"
 cmake --build "$b" --parallel 3 2>&1 | tee "$out/$m-build.log"
 if [[ "$m" == kcalc ]];then
   HOME="$out/smoke-home" XDG_RUNTIME_DIR="$out/smoke-runtime" QT_QPA_PLATFORM=offscreen ctest --test-dir "$b" --output-on-failure --no-tests=error 2>&1 | tee "$out/kcalc-tests.log"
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
test -f "$gear/lib/cmake/KExiv2Qt6/KExiv2Qt6Config.cmake"
test -f "$gear/lib/cmake/KF6BalooWidgets/KF6BalooWidgetsConfig.cmake"
for app in kcalc konsole kate kwrite ark; do test -x "$gear/bin/$app";done
cat > "$out/gear-smoke.sh" <<'SMOKE'
#!/usr/bin/env bash
set -euo pipefail
gear=$1;out=$2
for app in kcalc konsole kate kwrite ark;do
 "$gear/bin/$app" --version | tee "$out/$app-version.log"
 grep -F '25.12.4' "$out/$app-version.log"
done
# Real command execution through the terminal emulator, confined to this
# isolated test home and local fixture.
timeout 20 "$gear/bin/konsole" --nofork -e /bin/sh -c 'printf "native-konsole-ok\n" > "$1"' sh "$out/konsole-command.txt"
grep -Fx 'native-konsole-ok' "$out/konsole-command.txt"
printf 'Native Kate editor and Ark extraction fixture\n' > "$out/gear-smoke.txt"
"$gear/bin/kate" --new --block "$out/gear-smoke.txt" > "$out/kate-runtime.log" 2>&1 &
editor=$!;trap 'kill "$editor" 2>/dev/null || :' EXIT
for i in $(seq 1 50);do
 kill -0 "$editor"
 if xdotool search --onlyvisible --name 'gear-smoke.txt' >/dev/null 2>&1;then break;fi
 sleep .2
done
xdotool search --onlyvisible --name 'gear-smoke.txt' | tee "$out/kate-window.log"
test -s "$out/kate-window.log";kill "$editor";wait "$editor" || :;trap - EXIT
# Real extraction through Ark's archive frontend. Fixture is just one known
# local text file, with a fresh extraction directory and no external content.
mkdir "$out/extracted"
python3 - "$out" <<'PY'
import pathlib,sys,zipfile
p=pathlib.Path(sys.argv[1])
with zipfile.ZipFile(p/'gear-smoke.zip','w') as z:z.write(p/'gear-smoke.txt','gear-smoke.txt')
PY
timeout 30 "$gear/bin/ark" --batch --destination "$out/extracted" "$out/gear-smoke.zip" > "$out/ark-runtime.log" 2>&1
cmp "$out/gear-smoke.txt" "$out/extracted/gear-smoke.txt"
echo 'Native Gear 25.12.4 apps report real versions; Konsole command, Kate GUI and Ark extraction passed' | tee "$out/runtime-smoke.log"
SMOKE
HOME="$out/smoke-home" XDG_CONFIG_HOME="$out/smoke-home/.config" XDG_CACHE_HOME="$out/smoke-home/.cache" XDG_RUNTIME_DIR="$out/smoke-runtime" XDG_CONFIG_DIRS="$gear/etc/xdg:$plasma/etc/xdg:/etc/xdg" dbus-run-session -- xvfb-run -a env QT_QPA_PLATFORM=xcb bash "$out/gear-smoke.sh" "$gear" "$out"
python3 - "$base" "$prefix" "$out" <<'PYVERIFY'
import pathlib,sys,hashlib,re,subprocess,json,collections
base,prefix,out=map(pathlib.Path,sys.argv[1:]);base=base/prefix.relative_to('/')
def digest(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
gear=prefix/'gear-25.12.4';pfx=str(prefix)
oldfiles={p.relative_to(base).as_posix():digest(p) for p in base.rglob('*') if p.is_file() and not p.is_symlink()}
oldlinks={p.relative_to(base).as_posix():str(p.readlink()) for p in base.rglob('*') if p.is_symlink()}
afterfiles={p.relative_to(prefix).as_posix():digest(p) for p in prefix.rglob('*') if p.is_file() and not p.is_symlink() and gear not in p.parents}
afterlinks={p.relative_to(prefix).as_posix():str(p.readlink()) for p in prefix.rglob('*') if p.is_symlink() and gear not in p.parents}
assert len(oldfiles)==44551 and len(oldlinks)==24915 and oldfiles==afterfiles and oldlinks==afterlinks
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
  r=subprocess.check_output(['ldd',p],text=True);l.write(str(p)+'\n'+r+'\n');assert 'not found' not in r,p
  for name,link in re.findall(r'(libQt6\S+|libKF6\S+|libKExiv2Qt6\S+|libPlasmaActivities\S+|libkonsole\S+|libkate\S+|libkerfuffle\S+)\s+=>\s+(\S+)',r):
   if name.startswith('libQt6'):expect=[pfx+'/qt-6.10.3/lib/']
   elif name.startswith(('libKF6BalooWidgets','libKF6KExiv2','libKExiv2Qt6','libkonsole','libkate','libkerfuffle')):expect=[pfx+'/gear-25.12.4/lib/']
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
assert elf>=7
(out/'base-receipt.log').write_text(f'Exact accepted KWin input 2ea8862f8af869115d97e3284b9efe6ec96c60170ee0e4977edbc1fac85b9312; unchanged {len(oldfiles)} files, {len(oldlinks)} links. Gear {len(actualfiles)} files, {len(actuallinks)} links, {elf} native ELF; separate per-source ownership manifests.\n')
print('Gear files, links, ELF:',len(actualfiles),len(actuallinks),elf)
PYVERIFY
tar -C / -czf "$out/gear-foundation-payload.tar.gz" opt/switch-plasma6/gear-25.12.4
cp "$source/VERIFIED-GEAR-FOUNDATION-SOURCES.json" "$out/"
cp -a "$source/corresponding-source" "$out/"
cp "$source"/*-signature.log "$out/"
