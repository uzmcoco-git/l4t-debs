#!/bin/bash
set -euo pipefail
umask 022
core=$(realpath "$1"); out=$(realpath -m "$2")
mkdir "$out"
pfx=/opt/switch-plasma6; p=$pfx/plasma-6.6.7; qt=$pfx/qt-6.10.3; kf=$pfx/kf6-6.24.1; wl=$pfx/wayland-1.26.0; h=$pfx/plasma-helpers-6.6.7; e=$pfx/plasma-extras-6.6.7
export PATH="$p/bin:$e/bin:$h/bin:$kf/bin:$qt/bin:$qt/libexec:$wl/bin:$PATH"
export PKG_CONFIG_PATH="$p/lib/pkgconfig:$p/share/pkgconfig:$e/lib/pkgconfig:$h/lib/pkgconfig:$kf/lib/pkgconfig:$qt/lib/pkgconfig:$wl/lib/pkgconfig"
export CMAKE_PREFIX_PATH="$p:$e:$h:$kf:$qt:$wl" CC=gcc-14 CXX=g++-14
export QT_PLUGIN_PATH="$p/lib/qt6/plugins:$e/lib/qt6/plugins:$h/lib/qt6/plugins:$kf/lib/qt6/plugins:$qt/plugins"
export QML2_IMPORT_PATH="$p/lib/qt6/qml:$e/lib/qt6/qml:$h/lib/qt6/qml:$kf/lib/qt6/qml:$qt/qml" QML_IMPORT_PATH="$p/lib/qt6/qml:$e/lib/qt6/qml:$h/lib/qt6/qml:$kf/lib/qt6/qml:$qt/qml"
export XDG_DATA_DIRS="$p/share:$e/share:$h/share:$kf/share:/usr/share"
"$qt/bin/qtpaths" --qt-version |grep -Fx 6.10.3
mkdir "$out/source"; cd "$out/source"
base=https://download.kde.org/stable/plasma/6.6.7/kinfocenter-6.6.7.tar.xz
curl -fsSL --retry 3 "$base" -o kinfocenter.tar.xz
curl -fsSL --retry 3 "$base.sig" -o kinfocenter.tar.xz.sig
echo '6e95f42aca77efb2d8d87270f1d9edbaad92dac4273590edb913816d2f4aa678  kinfocenter.tar.xz' |sha256sum -c -
echo 'e9e765dd886f1a3ad950324472a485cf50fb610398eb92d497ffbc96d9c7d4e7  kinfocenter.tar.xz.sig' |sha256sum -c -
key=$(realpath "${GITHUB_WORKSPACE}/packages/plasma66-candidate/plasma-accessories-stage/reference/plasma-release-key.asc")
mkdir -m700 "$out/gpg"
gpg --homedir "$out/gpg" --batch --dearmor -o "$out/gpg/keyring.gpg" "$key"
gpg --homedir "$out/gpg" --batch --no-default-keyring --keyring "$out/gpg/keyring.gpg" --status-fd 1 --verify kinfocenter.tar.xz.sig kinfocenter.tar.xz > "$out/signature.log"
grep -E '^\[GNUPG:\] VALIDSIG B3CB366552540BE06EE9AD9711968C44928CAEFC .* 0AAC775BB6437A8D9AF7A3ACFE0784117FBCE11D$' "$out/signature.log"
tar -xf kinfocenter.tar.xz
# The accepted Switch Qt build has no Vulkan QPA support. Keep genuine OpenGL
# reporting, don't compile a Vulkan helper that cannot run on this SDK.
test ! -e "$qt/include/QtGui/QVulkanInstance"
python3 - <<'PYPORT'
from pathlib import Path
base=Path("kinfocenter-6.6.7/kcms/about-distro/src")
for rel in ("GPUEntry.h","opengl-helper/main.cpp"):
 p=base/rel; text=p.read_text(); assert "#include <QVulkanInstance>" in text
 text=text.replace("#include <QVulkanInstance>","#include <vulkan/vulkan_core.h>" + ("\n#include <QScopeGuard>" if rel.endswith("main.cpp") else ""))
 p.write_text(text)
p=base/"CMakeLists.txt"; t=p.read_text(); assert t.count("add_subdirectory(vulkan-helper)")==1
p.write_text(t.replace("add_subdirectory(vulkan-helper)","# Vulkan helper omitted because private Qt was compiled without Vulkan."))
p=base/"GPUEntryFactory.cpp";t=p.read_text()
anchor='auto vulkanHelperExecutable = QStandardPaths::findExecutable("kinfocenter-vulkan-helper", searchPaths());'
assert t.count(anchor)==1
p.write_text(t.replace(anchor,anchor+"\n    if (vulkanHelperExecutable.isEmpty()) { return {}; }"))
PYPORT
root="$out/root"
cmake -S kinfocenter-6.6.7 -B "$out/build" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$p" -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_INSTALL_RPATH="$p/lib;$e/lib;$h/lib;$kf/lib;$qt/lib;$wl/lib" -DCMAKE_INSTALL_RPATH_USE_LINK_PATH=OFF -DKDE_INSTALL_LIBDIR=lib -DKDE_INSTALL_LIBEXECDIR=lib/libexec -DKDE_INSTALL_QTPLUGINDIR=lib/qt6/plugins -DKDE_INSTALL_QMLDIR=lib/qt6/qml -DKDE_INSTALL_USE_QT_SYS_PATHS=OFF -DKDE_INSTALL_SYSCONFDIR=etc -DBUILD_TESTING=OFF -DBUILD_DOC=OFF 2>&1 |tee "$out/configure.log"
cmake --build "$out/build" --parallel 3 2>&1 |tee "$out/build.log"
DESTDIR="$root" cmake --install "$out/build" 2>&1 |tee "$out/install.log"
test -f "$root$p/lib/qt6/plugins/plasma/kcms/kcm_about-distro.so"
test -L "$root$p/bin/kinfocenter"
[[ $(readlink "$root$p/bin/kinfocenter") == "$p/bin/systemsettings" ]]
# Reject overlap with the already installed desktop SDK or writes outside its private prefix.
python3 - "$root" "$p" <<'PY'
import pathlib,sys
root=pathlib.Path(sys.argv[1]); private=root/pathlib.Path(sys.argv[2]).relative_to('/')
for f in root.rglob('*'):
 if f.is_file() or f.is_symlink():
  assert private in f.parents or f == root/'opt/switch-plasma6/kf6-6.24.1/share/polkit-1/actions/org.kde.kinfocenter.dmidecode.policy',f
  dest=pathlib.Path('/')/f.relative_to(root)
  assert not dest.exists() and not dest.is_symlink(),dest
PY
mkdir "$root/DEBIAN" "$out/dependency-work"
mkdir "$out/dependency-work/debian"
cp "$core/private-shlibs.local" "$out/dependency-work/debian/shlibs.local"
printf 'Source: switch-plasma66-kinfocenter\nSection: kde\nPriority: optional\nMaintainer: Switch L4T Packaging <packages@localhost>\nStandards-Version: 4.6.2\n\nPackage: switch-plasma66-kinfocenter\nArchitecture: arm64\nDescription: Private native KInfoCenter\n' > "$out/dependency-work/debian/control"
# Derive system dependencies instead of claiming unknown ABI compatibility.
python3 - "$root" "$out" "$p" "$e" "$h" "$kf" "$qt" "$wl" <<'PY'
import pathlib,subprocess,sys
root,out=map(pathlib.Path,sys.argv[1:3]);prefixes=sys.argv[3:]
files=[]
for f in root.rglob('*'):
 if f.is_file() and not f.is_symlink():
  with f.open('rb') as b:
   if b.read(4)==b'\x7fELF':files.append(f)
assert files
# Install candidate bytes only to the disposable runner private prefix so ldd resolves intra-package libraries.
subprocess.run(['sudo','cp','-a',str(root/'opt')+'/.','/opt/'],check=True)
real=[pathlib.Path('/')/f.relative_to(root) for f in files]
with (out/'ldd.log').open('w') as log:
 for f in real:
  v=subprocess.check_output(['ldd',str(f)],text=True)
  assert 'not found' not in v and 'libQt5' not in v,(f,v)
  log.write(str(f)+'\n'+v+'\n')
args=['dpkg-shlibdeps','-O','-xswitch-plasma66-kinfocenter']+['-l'+x+'/lib' for x in prefixes]+['-e'+str(f) for f in real]
r=subprocess.run(args,cwd=out/'dependency-work',capture_output=True,text=True)
(out/'shlibdeps.log').write_text(r.stdout+r.stderr)
assert r.returncode==0,r.stderr[-3000:]
deps=next(x.split('=',1)[1] for x in r.stdout.splitlines() if x.startswith('shlibs:Depends='))
text='Package: switch-plasma66-kinfocenter\nVersion: 6.6.7-1+24.04\nArchitecture: arm64\nMaintainer: Switch L4T Packaging <packages@localhost>\nPriority: optional\nSection: kde\nDepends: switch-plasma66-desktop-core (= 6.6.7-1+24.04), '+deps+'\nDescription: Native Plasma 6.6.7 KInfoCenter and About This System\n Private prefix, native Ubuntu Noble ARM64.\n'
(root/'DEBIAN/control').write_text(text)
PY
dpkg-deb --root-owner-group -Zxz -b "$root" "$out/switch-plasma66-kinfocenter_6.6.7-1+24.04_arm64.deb"
(cd "$out";sha256sum *.deb > SHA256SUMS)
rm -rf "$out/build" "$out/root" "$out/source/kinfocenter-6.6.7" "$out/gpg" "$out/dependency-work"
echo 'KInfoCenter native build, ELF and DEB passed; graphical validation still required' |tee "$out/result.log"

