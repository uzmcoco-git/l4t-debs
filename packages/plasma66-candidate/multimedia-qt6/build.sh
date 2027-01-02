#!/bin/bash
set -euo pipefail
umask 022
core=$(realpath "$1"); out=$(realpath -m "$2"); mkdir -p "$out"
here=$(cd "$(dirname "$0")" && pwd)
pfx=/opt/switch-plasma6; p=$pfx/plasma-6.6.7; qt=$pfx/qt-6.10.3; kf=$pfx/kf6-6.24.1; wl=$pfx/wayland-1.26.0; h=$pfx/plasma-helpers-6.6.7; e=$pfx/plasma-extras-6.6.7; gm=$pfx/gear-media-25.12.4
export PATH="$gm/bin:$p/bin:$e/bin:$h/bin:$kf/bin:$qt/bin:$qt/libexec:$wl/bin:$PATH" CC=gcc-14 CXX=g++-14
export PKG_CONFIG_PATH="$gm/lib/pkgconfig:$p/lib/pkgconfig:$p/share/pkgconfig:$e/lib/pkgconfig:$h/lib/pkgconfig:$kf/lib/pkgconfig:$qt/lib/pkgconfig:$wl/lib/pkgconfig"
export CMAKE_PREFIX_PATH="$gm:$p:$e:$h:$kf:$qt:$wl"
export QT_PLUGIN_PATH="$gm/lib/qt6/plugins:$p/lib/qt6/plugins:$e/lib/qt6/plugins:$h/lib/qt6/plugins:$kf/lib/qt6/plugins:$qt/plugins"
export QML2_IMPORT_PATH="$gm/lib/qt6/qml:$p/lib/qt6/qml:$e/lib/qt6/qml:$h/lib/qt6/qml:$kf/lib/qt6/qml:$qt/qml" QML_IMPORT_PATH="$gm/lib/qt6/qml:$p/lib/qt6/qml:$e/lib/qt6/qml:$h/lib/qt6/qml:$kf/lib/qt6/qml:$qt/qml"
export XDG_DATA_DIRS="$gm/share:$p/share:$e/share:$h/share:$kf/share:/usr/share"
"$qt/bin/qtpaths" --qt-version |grep -Fx 6.10.3
mkdir -p "$out/source" "$out/gpg"; chmod 700 "$out/gpg"; cd "$out/source"
gpg --homedir "$out/gpg" --batch --dearmor -o "$out/gpg/george.gpg" "$here/george.asc"
gpg --homedir "$out/gpg" --batch --dearmor -o "$out/gpg/gear.gpg" "$here/../gear-media-stage/reference/gear-release-key.asc"
download() {
 local url=$1 f=${1##*/} hash=$2 sig=$3 key=$4 fingerprint=$5 primary=$6
 curl -fsSL --retry 3 "$url" -o "$f"; curl -fsSL --retry 3 "$url.sig" -o "$f.sig"
 printf '%s  %s\n' "$hash" "$f" "$sig" "$f.sig" |sha256sum -c -
 gpg --homedir "$out/gpg" --batch --no-default-keyring --keyring "$out/gpg/$key.gpg" --status-fd 1 --verify "$f.sig" "$f" >"$out/$f.signature.log"
 grep -E "^\\[GNUPG:\\] VALIDSIG $fingerprint .* $primary$" "$out/$f.signature.log"
 tar -xf "$f"
}
download https://download.kde.org/stable/haruna/1.9.0/haruna-1.9.0.tar.xz cb8b2a58ff394379d3d60d9b24f30e192df4b850bd9b2449df3a4333403da647 55fbefaf0bd5ca5b0d71198d6a74346386222d74956008d6684645351ba6398b george 4E421C6554B89766DF9B7A37E12AB207C8755905 4E421C6554B89766DF9B7A37E12AB207C8755905
download https://download.kde.org/stable/mpvqt/mpvqt-1.2.0.tar.xz 8660ad79c0d60fed77f29b36e1742841466af5405de702c81a121e6eeb625ebb 4c1d5c3214387622d54ecdcd8ee84d56c62198646301b35224f1526c1d57e678 george 4E421C6554B89766DF9B7A37E12AB207C8755905 4E421C6554B89766DF9B7A37E12AB207C8755905
download https://download.kde.org/stable/release-service/25.12.4/src/elisa-25.12.4.tar.xz 18964c678dae88288279e556fc1c243c36c8e322f5caea2773f709a966be5c05 a1ae0ea386dfe4795cc9f21acd4f098b7eef516682ce77c4fd9290c2534dec44 gear CC3A9DCD1869200ADDB6224C1289A87E760890E1 BB3BBC09300B996BB6410F0DA46B764DA84B2EE8
# Use exact Ubuntu Noble KDSingleApplication source via authenticated APT.
sudo python3 - <<'PY'
from pathlib import Path
paths=list(Path('/etc/apt/sources.list.d').glob('ubuntu*.sources'));assert paths
for p in paths:p.write_text(p.read_text().replace('Types: deb\n','Types: deb deb-src\n'))
PY
sudo apt-get update
apt-get source kdsingleapplication=1.0.0-2build2
kdsource=$(find . -maxdepth 1 -type d -iname 'kdsingleapplication-*' -print -quit); test -n "$kdsource"
cmake -S "$kdsource" -B "$out/build-kd" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$out/kd-install" -DINSTALL_LIBRARY_DIR="$out/kd-install/lib" -DINSTALL_ARCHIVE_DIR="$out/kd-install/lib" -DKDSINGLEAPPLICATION_INCLUDEDIR="$out/kd-install/include" -DKDSingleApplication_QT6=ON -DKDSingleApplication_STATIC=ON -DKDSingleApplication_EXAMPLES=OFF -DKDSingleApplication_TESTS=OFF -DCMAKE_POSITION_INDEPENDENT_CODE=ON 2>&1 |tee "$out/kd-configure.log"
cmake --build "$out/build-kd" --parallel 3 2>&1 |tee "$out/kd-build.log"
cmake --install "$out/build-kd" 2>&1 |tee "$out/kd-install.log"
export CMAKE_PREFIX_PATH="$out/kd-install:$CMAKE_PREFIX_PATH"
# Build against the private Qt6 SDK; system libmpv/FFmpeg are Noble ABI.
# Resolve indirect KF6 dependencies using the same private Wayland libraries as the runtime.
export LD_LIBRARY_PATH="$gm/lib:$p/lib:$e/lib:$h/lib:$kf/lib:$qt/lib:$wl/lib"
linkdirs="-Wl,-rpath-link,$gm/lib:$p/lib:$e/lib:$h/lib:$kf/lib:$qt/lib:$wl/lib"
common=(-DCMAKE_EXE_LINKER_FLAGS="$linkdirs" -DCMAKE_SHARED_LINKER_FLAGS="$linkdirs" -DCMAKE_MODULE_LINKER_FLAGS="$linkdirs" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$gm" -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_INSTALL_RPATH="$gm/lib;$p/lib;$e/lib;$h/lib;$kf/lib;$qt/lib;$wl/lib" -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF -DKDE_INSTALL_LIBDIR=lib -DKDE_INSTALL_LIBEXECDIR=lib/libexec -DKDE_INSTALL_QTPLUGINDIR=lib/qt6/plugins -DKDE_INSTALL_QMLDIR=lib/qt6/qml -DKDE_INSTALL_USE_QT_SYS_PATHS=OFF -DKDE_INSTALL_SYSCONFDIR=etc -DBUILD_TESTING=OFF -DBUILD_DOC=OFF)
cmake -S mpvqt-1.2.0 -B "$out/build-mpvqt" "${common[@]}" -DBUILD_EXAMPLES=OFF 2>&1 |tee "$out/mpvqt-configure.log"
cmake --build "$out/build-mpvqt" --parallel 3 2>&1 |tee "$out/mpvqt-build.log"
DESTDIR="$out/haruna-root" cmake --install "$out/build-mpvqt"
sudo cp -a "$out/haruna-root/opt/." /opt/
# Tegra L4T FFmpeg already provides dedicated NVV4L2 decoders. Prefer these
# for supported codecs and keep the normal software fallback for others.
python3 - <<'PY'
from pathlib import Path
root=Path('haruna-1.9.0/src');decoders='lavc:h264_nvv4l2,lavc:hevc_nvv4l2,lavc:mpeg2_nvv4l2,lavc:mpeg4_nvv4l2,lavc:vp8_nvv4l2,lavc:vp9_nvv4l2,'
p=root/'settings/playbacksettings.kcfg';s=p.read_text();a='<entry name="HWDecoding" type="String">\n      <default>auto</default>';assert s.count(a)==1;p.write_text(s.replace(a,a.replace('>auto<','>nvv4l2<')))
for f in ('mpv/mpvitem.cpp','mpv/mpvpreview.cpp'):
 p=root/f;s=p.read_text();a='    setProperty(MpvProperties::self()->HardwareDecoding, PlaybackSettings::hWDecoding());';assert s.count(a)==1
 s=s.replace(a,'    const bool tegraDecoding = PlaybackSettings::hWDecoding() == u"nvv4l2"_s;\n    setProperty(u"vd"_s, tegraDecoding ? u"'+decoders+'"_s : u""_s);\n    setProperty(MpvProperties::self()->HardwareDecoding, tegraDecoding ? u"no"_s : PlaybackSettings::hWDecoding());');p.write_text(s)
p=root/'qml/Main.qml';s=p.read_text();a='            mpv.setProperty(MpvProperties.HardwareDecoding, PlaybackSettings.hWDecoding)';assert s.count(a)==1
s=s.replace(a,'            const tegra = PlaybackSettings.hWDecoding === "nvv4l2";\n            mpv.setProperty("vd", tegra ? "'+decoders+'" : "");\n            mpv.setProperty(MpvProperties.HardwareDecoding, tegra ? "no" : PlaybackSettings.hWDecoding)');p.write_text(s)
p=root/'qml/Settings/PlaybackSettings.qml';s=p.read_text();a='                    ListElement { key: "vaapi"; }';assert s.count(a)==1;s=s.replace(a,'                    ListElement { key: "nvv4l2"; }\n'+a);p.write_text(s)
PY
cmake -S haruna-1.9.0 -B "$out/build-haruna" "${common[@]}" 2>&1 |tee "$out/haruna-configure.log"
cmake --build "$out/build-haruna" --parallel 3 2>&1 |tee "$out/haruna-build.log"
DESTDIR="$out/haruna-root" cmake --install "$out/build-haruna"
cmake -S elisa-25.12.4 -B "$out/build-elisa" "${common[@]}" -DCMAKE_DISABLE_FIND_PACKAGE_LIBVLC=TRUE -DCMAKE_DISABLE_FIND_PACKAGE_UPNPQT=TRUE 2>&1 |tee "$out/elisa-configure.log"
cmake --build "$out/build-elisa" --parallel 3 2>&1 |tee "$out/elisa-build.log"
DESTDIR="$out/elisa-root" cmake --install "$out/build-elisa"
# The private MpvQt headers/cmake files are development-only; runtime library is bundled
# in Haruna, no extra user-facing package.
rm -rf "$out/haruna-root$gm/include" "$out/haruna-root$gm/lib/cmake/MpvQt"
test -x "$out/haruna-root$gm/bin/haruna";test -x "$out/elisa-root$gm/bin/elisa"
sudo cp -a "$out/haruna-root/opt/." /opt/
sudo cp -a "$out/elisa-root/opt/." /opt/
for app in haruna elisa; do
  pkgroot="$out/$app-root"; pkg=switch-plasma66-$app
  ver=1.9.0-2+24.04; [[ $app == haruna ]] || ver=25.12.4-1+24.04
  mkdir -p "$pkgroot/DEBIAN" "$out/deps-$app/debian"
  cp "$core/private-shlibs.local" "$out/deps-$app/debian/shlibs.local"
  echo 'libMpvQt 3 switch-plasma66-haruna (= 1.9.0-2+24.04)' >>"$out/deps-$app/debian/shlibs.local"
  echo 'libelisaLib 0 switch-plasma66-elisa (= 25.12.4-1+24.04)' >>"$out/deps-$app/debian/shlibs.local"
  printf 'Source: %s\nSection: kde\nPriority: optional\nMaintainer: Switch L4T Packaging <packages@localhost>\nStandards-Version: 4.6.2\n\nPackage: %s\nArchitecture: arm64\nDescription: Native Qt6 application\n' "$pkg" "$pkg" >"$out/deps-$app/debian/control"
  python3 - "$pkgroot" "$out" "$app" "$pkg" "$ver" "$gm" "$p" "$e" "$h" "$kf" "$qt" "$wl" <<'PY'
import pathlib,subprocess,sys
root,out=map(pathlib.Path,sys.argv[1:3]);app,pkg,ver=sys.argv[3:6];prefixes=sys.argv[6:]; private=root/pathlib.Path(prefixes[0]).relative_to('/')
files=[]
for f in root.rglob('*'):
 if f.is_file() or f.is_symlink():
  if root/'DEBIAN' in f.parents:continue
  assert private in f.parents,f
  if f.is_file() and not f.is_symlink():
   with f.open('rb') as b:
    if b.read(4)==b'\x7fELF':files.append(pathlib.Path('/')/f.relative_to(root))
assert files
with (out/f'{app}-ldd.log').open('w') as log:
 for f in files:
  v=subprocess.check_output(['ldd',str(f)],text=True)
  assert 'not found' not in v and 'libQt5' not in v,(f,v)
  for line in v.splitlines():
   if 'libQt6' in line and '=>' in line:assert '/opt/switch-plasma6/qt-6.10.3/' in line,line
  log.write(str(f)+'\n'+v+'\n')
r=subprocess.run(['dpkg-shlibdeps','-O','-x'+pkg]+['-l'+x+'/lib' for x in prefixes]+['-e'+str(f) for f in files],cwd=out/f'deps-{app}',capture_output=True,text=True)
(out/f'{app}-shlibdeps.log').write_text(r.stdout+r.stderr)
assert r.returncode==0,r.stderr[-3000:]
deps=next(x.split('=',1)[1] for x in r.stdout.splitlines() if x.startswith('shlibs:Depends='))
(root/'DEBIAN/control').write_text(f'Package: {pkg}\nVersion: {ver}\nArchitecture: arm64\nMaintainer: Switch L4T Packaging <packages@localhost>\nPriority: optional\nSection: video\nDepends: switch-plasma66-desktop-core (= 6.6.7-1+24.04), {deps}\nDescription: Native Qt6 {app} for Switch Plasma 6\n Private KDE Gear location, native Ubuntu Noble ARM64.\n')
PY
  dpkg-deb --root-owner-group -Zxz -b "$pkgroot" "$out/${pkg}_${ver}_arm64.deb"
done
# Isolated GUI smoke; synthetic test video/silent audio only.
ffmpeg -hide_banner -loglevel error -f lavfi -i testsrc2=size=640x360:rate=30 -t 2 -c:v libx264 -pix_fmt yuv420p -an "$out/test.mp4"
ffmpeg -hide_banner -loglevel error -f lavfi -i anullsrc=r=44100:cl=stereo -t 2 "$out/test.wav"
export QT_QPA_PLATFORM=xcb QSG_RHI_BACKEND=opengl LIBGL_ALWAYS_SOFTWARE=1
export HOME="$out/test-home" XDG_CONFIG_HOME="$out/test-config" XDG_CACHE_HOME="$out/test-cache" XDG_DATA_HOME="$out/test-data"
mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME" "$XDG_DATA_HOME"
xvfb-run -a -s '-screen 0 1280x720x24 -noreset' dbus-run-session -- bash -c '
set -e
"$1/bin/haruna" "$2/test.mp4" >"$2/haruna-smoke.log" 2>&1 & hp=$!
"$1/bin/elisa" "$2/test.wav" >"$2/elisa-smoke.log" 2>&1 & ep=$!
trap "kill $hp $ep 2>/dev/null || true" EXIT
sleep 12; kill -0 "$hp"; kill -0 "$ep"
xdotool search --onlyvisible --pid "$hp" |tee "$2/haruna-windows.txt"
xdotool search --onlyvisible --pid "$ep" |tee "$2/elisa-windows.txt"
if grep -E "module .* is not installed|failed to load|Type .* unavailable|undefined symbol" "$2/haruna-smoke.log" "$2/elisa-smoke.log"; then exit 1; fi
' _ "$gm" "$out"
(cd "$out"; sha256sum ./*.deb >SHA256SUMS)
rm -rf "$out"/build-* "$out/haruna-root" "$out/elisa-root" "$out/kd-install" "$out/gpg" "$out"/deps-*
echo 'Haruna and Elisa package/GUI smoke passed; real Switch hardware playback pending.' |tee "$out/result.log"
