#!/bin/bash
set -euo pipefail
umask 022
core=$(realpath "$1"); out=$(realpath -m "$2"); mkdir -p "$out"
here=$(cd "$(dirname "$0")" && pwd)
pfx=/opt/switch-plasma6; p=$pfx/plasma-6.6.7; qt=$pfx/qt-6.10.3; kf=$pfx/kf6-6.24.1; wl=$pfx/wayland-1.26.0; h=$pfx/plasma-helpers-6.6.7; e=$pfx/plasma-extras-6.6.7; k=$pfx/plasma-keyboard-x11-6.6.7
export PATH="$p/bin:$e/bin:$h/bin:$kf/bin:$qt/bin:$qt/libexec:$wl/bin:$PATH" CC=gcc-14 CXX=g++-14
export PKG_CONFIG_PATH="$p/lib/pkgconfig:$p/share/pkgconfig:$e/lib/pkgconfig:$h/lib/pkgconfig:$kf/lib/pkgconfig:$qt/lib/pkgconfig:$wl/lib/pkgconfig"
export CMAKE_PREFIX_PATH="$p:$e:$h:$kf:$qt:$wl"
export QT_PLUGIN_PATH="$k/lib/qt6/plugins:$p/lib/qt6/plugins:$e/lib/qt6/plugins:$h/lib/qt6/plugins:$kf/lib/qt6/plugins:$qt/plugins"
export QML2_IMPORT_PATH="$k/lib/qt6/qml:$p/lib/qt6/qml:$e/lib/qt6/qml:$h/lib/qt6/qml:$kf/lib/qt6/qml:$qt/qml" QML_IMPORT_PATH="$k/lib/qt6/qml:$p/lib/qt6/qml:$e/lib/qt6/qml:$h/lib/qt6/qml:$kf/lib/qt6/qml:$qt/qml"
export XDG_DATA_DIRS="$k/share:$p/share:$e/share:$h/share:$kf/share:/usr/share"
"$qt/bin/qtpaths" --qt-version |grep -Fx 6.10.3
mkdir "$out/source"; cd "$out/source"
base=https://download.kde.org/stable/plasma/6.6.7/plasma-keyboard-6.6.7.tar.xz
curl -fsSL --retry 3 "$base" -o plasma-keyboard.tar.xz
curl -fsSL --retry 3 "$base.sig" -o plasma-keyboard.tar.xz.sig
printf '%s\n' '5e536ad0622ca741555071fe4a53b727eafbc64b0652b48971920d0f407ab1f2  plasma-keyboard.tar.xz' 'dc543f6e5a254e7467de7a601fdd0d4a29e4c580bf814e17ec8b089f62208cc3  plasma-keyboard.tar.xz.sig' |sha256sum -c -
key="$(realpath "$here/../plasma-accessories-stage/reference/plasma-release-key.asc")"; mkdir -m700 "$out/gpg"
gpg --homedir "$out/gpg" --batch --dearmor -o "$out/gpg/keyring.gpg" "$key"
gpg --homedir "$out/gpg" --batch --no-default-keyring --keyring "$out/gpg/keyring.gpg" --status-fd 1 --verify plasma-keyboard.tar.xz.sig plasma-keyboard.tar.xz >"$out/signature.log"
grep -E '^\[GNUPG:\] VALIDSIG B3CB366552540BE06EE9AD9711968C44928CAEFC .* 0AAC775BB6437A8D9AF7A3ACFE0784117FBCE11D$' "$out/signature.log"
# The X11 event backend is exercised only in isolated Xvfb, with a synthetic target.
"$CXX" -std=c++20 -Wall -Wextra -I"$here" "$here/x11keysender.cpp" "$here/test-x11keysender.cpp" -lX11 -lXtst -o "$out/test-keys"
xvfb-run -a -s '-screen 0 1280x720x24 -noreset' bash -c 'set -e; setxkbmap us; setxkbmap -query; "$1"; setxkbmap tr; setxkbmap -query; "$1" tr' _ "$out/test-keys" |tee "$out/x11-test.log"
tar -xf plasma-keyboard.tar.xz
python3 "$here/prepare.py" plasma-keyboard-6.6.7
pkgroot="$out/root"
cmake -S plasma-keyboard-6.6.7 -B "$out/build" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$k" -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_INSTALL_RPATH="$k/lib;$p/lib;$e/lib;$h/lib;$kf/lib;$qt/lib;$wl/lib" -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF -DKDE_INSTALL_LIBDIR=lib -DKDE_INSTALL_LIBEXECDIR=lib/libexec -DKDE_INSTALL_QTPLUGINDIR=lib/qt6/plugins -DKDE_INSTALL_QMLDIR=lib/qt6/qml -DKDE_INSTALL_USE_QT_SYS_PATHS=OFF -DKDE_INSTALL_SYSCONFDIR=etc -DBUILD_TESTING=OFF -DBUILD_DOC=OFF 2>&1 |tee "$out/configure.log"
cmake --build "$out/build" --parallel 3 2>&1 |tee "$out/build.log"
DESTDIR="$pkgroot" cmake --install "$out/build" 2>&1 |tee "$out/install.log"
test -x "$pkgroot$k/bin/plasma-keyboard"
install -D -m755 "$here/switch-keyboard-toggle.py" "$pkgroot$k/bin/switch-keyboard-toggle"
python3 -c 'import ast,sys;ast.parse(open(sys.argv[1]).read())' "$pkgroot$k/bin/switch-keyboard-toggle"
python3 - "$pkgroot" "$k" <<'PY'
from pathlib import Path
import sys
root=Path(sys.argv[1]);private=root/Path(sys.argv[2]).relative_to('/')
for f in root.rglob('*'):
 if f.is_file() or f.is_symlink():
  assert private in f.parents,f
  dest=Path('/')/f.relative_to(root)
  assert not dest.exists() and not dest.is_symlink(),dest
PY
mkdir -p "$out/dependency-work/debian" "$pkgroot/DEBIAN"
cp "$core/private-shlibs.local" "$out/dependency-work/debian/shlibs.local"
printf 'Source: switch-plasma66-keyboard-x11\nSection: kde\nPriority: optional\nMaintainer: Switch L4T Packaging <packages@localhost>\nStandards-Version: 4.6.2\n\nPackage: switch-plasma66-keyboard-x11\nArchitecture: arm64\nDescription: Experimental X11 Plasma Keyboard\n' >"$out/dependency-work/debian/control"
sudo cp -a "$pkgroot/opt/." /opt/
python3 - "$pkgroot" "$out" "$k" "$p" "$e" "$h" "$kf" "$qt" "$wl" <<'PY'
import pathlib,subprocess,sys
root,out=map(pathlib.Path,sys.argv[1:3]);prefixes=sys.argv[3:]
files=[]
for f in root.rglob('*'):
 if f.is_file() and not f.is_symlink():
  with f.open('rb') as b:
   if b.read(4)==b'\x7fELF':files.append(pathlib.Path('/')/f.relative_to(root))
assert files
with (out/'ldd.log').open('w') as log:
 for f in files:
  v=subprocess.check_output(['ldd',str(f)],text=True)
  assert 'not found' not in v and 'libQt5' not in v,(f,v)
  log.write(str(f)+'\n'+v+'\n')
r=subprocess.run(['dpkg-shlibdeps','-O','-xswitch-plasma66-keyboard-x11']+['-l'+x+'/lib' for x in prefixes]+['-e'+str(f) for f in files],cwd=out/'dependency-work',capture_output=True,text=True)
(out/'shlibdeps.log').write_text(r.stdout+r.stderr)
assert r.returncode==0,r.stderr[-3000:]
deps=next(x.split('=',1)[1] for x in r.stdout.splitlines() if x.startswith('shlibs:Depends='))
(root/'DEBIAN/control').write_text('Package: switch-plasma66-keyboard-x11\nVersion: 6.6.7-3+24.04\nArchitecture: arm64\nMaintainer: Switch L4T Packaging <packages@localhost>\nPriority: optional\nSection: kde\nDepends: switch-plasma66-desktop-core (= 6.6.7-1+24.04), python3-xlib, '+deps+'\nDescription: Experimental native Plasma Keyboard X11 frontend\n Isolated private prefix; Plasma 6 X11 plus-button shortcut starts on login; Onboard remains available.\n')
PY
# Render the actual official Breeze panel in an isolated 1280x720 X11 server.
export QT_QPA_PLATFORM=xcb QT_QUICK_BACKEND=software
export XDG_CONFIG_HOME="$out/test-config" XDG_CACHE_HOME="$out/test-cache" XDG_DATA_HOME="$out/test-data"
mkdir -p "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME" "$XDG_DATA_HOME"
xvfb-run -a -s '-screen 0 1280x720x24 -noreset' bash -c '
 set -e
 setxkbmap tr
 "$1/bin/plasma-keyboard" >"$2/panel.log" 2>&1 &
 pid=$!; trap "kill $pid 2>/dev/null || true" EXIT
 sleep 8; kill -0 "$pid"
 xdotool search --onlyvisible --pid "$pid" | tee "$2/panel-windows.txt"
 if grep -E "module .* is not installed|failed to load|Cannot run plasma-keyboard standalone|Type .* unavailable" "$2/panel.log"; then exit 1; fi
 xwininfo -root -tree >"$2/xwininfo.txt"
' _ "$k" "$out"
# Automatic registration is restricted by the runtime helper to Nintendo Plasma 6 X11.
install -d "$pkgroot/etc/xdg/autostart"
cat >"$pkgroot/etc/xdg/autostart/switch-plasma-keyboard-x11-toggle.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Plasma Keyboard Shortcut
Name[tr]=Plasma Klavye Kısayolu
Exec=$k/bin/switch-keyboard-toggle
TryExec=$k/bin/switch-keyboard-toggle
OnlyShowIn=KDE;
NoDisplay=true
Terminal=false
X-KDE-autostart-phase=2
EOF
dpkg-deb --root-owner-group -Zxz -b "$pkgroot" "$out/switch-plasma66-keyboard-x11_6.6.7-3+24.04_arm64.deb"
(cd "$out"; sha256sum ./*.deb >SHA256SUMS)
rm -rf "$out/build" "$out/root" "$out/source/plasma-keyboard-6.6.7" "$out/gpg" "$out/dependency-work"
echo 'Candidate X11 backend and panel smoke tests passed; physical touch, focus, and Turkish text still require device tests.' |tee "$out/result.log"
