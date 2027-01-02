#!/bin/bash
set -euo pipefail
out="${1:?output path required}"
mkdir -p "$out"
out=$(realpath "$out")
[[ $(dpkg --print-architecture) == arm64 ]]
. /etc/os-release
[[ "$ID:$VERSION_CODENAME" == ubuntu:noble ]]
# Source downloads are verified by apt using the runner's official Ubuntu archive keyring.
sudo python3 - <<'PY'
from pathlib import Path
paths=list(Path('/etc/apt/sources.list.d').glob('ubuntu*.sources'))
assert paths, "Ubuntu deb822 sources not found"
for p in paths:
    t=p.read_text()
    p.write_text(t.replace('Types: deb\n','Types: deb deb-src\n'))
PY
sudo apt-get update
sudo apt-get install -y --no-install-recommends devscripts equivs build-essential dpkg-dev xvfb xauth xdotool qml6-module-qtquick qml6-module-qtquick-window qml6-module-qtqml qml6-module-qtqml-models qml6-module-qtqml-workerscript
work=$(mktemp -d)
cd "$work"
apt-get source sddm=0.20.0-2ubuntu4.2
printf '%s\n' '467c8bd91e0d4f76d4bc4e57ab334f1f48a33478482ba9476d93b0b3d7ace9fb  sddm_0.20.0.orig.tar.gz' '3dc07594f582d8ffbd9bdd18884fff11fdb0cbc6221792277bb6928df4f81805  sddm_0.20.0-2ubuntu4.2.debian.tar.xz' | sha256sum -c
cd sddm-0.20.0
python3 - <<'PY'
from pathlib import Path
p=Path('debian/control');s=p.read_text()
replacements={
    'qml-module-qttest <!nocheck>':'qml6-module-qttest <!nocheck>',
    'qtbase5-dev (>= 5.15.0~)':'qt6-base-dev (>= 6.4~)',
    'qtdeclarative5-dev (>= 5.15.0~)':'qt6-declarative-dev (>= 6.4~)',
    'qttools5-dev,':'qt6-tools-dev,',
    'qttools5-dev-tools (>= 5.15.0~)':'qt6-tools-dev-tools, qt6-l10n-tools',
    'qml-module-qtquick2,':'qml6-module-qtquick,\n         qml6-module-qtquick-window,\n         qml6-module-qtqml,\n         qml6-module-qtqml-models,\n         qml6-module-qtqml-workerscript,',
    'Suggests: libpam-kwallet5, qtvirtualkeyboard-plugin':'Suggests: qml6-module-qtquick-virtualkeyboard'
}
for a,b in replacements.items():
    assert a in s,a
    s=s.replace(a,b)
p.write_text(s)
p=Path('debian/rules');s=p.read_text();assert 'SDDM_CMAKE_ARGS = ' in s
p.write_text(s.replace('SDDM_CMAKE_ARGS = ','SDDM_CMAKE_ARGS = -DBUILD_WITH_QT6=ON '))
p=Path('debian/sddm.install');s=p.read_text();assert '/qt5/qml' in s;p.write_text(s.replace('/qt5/qml','/qt6/qml'))
PY
DEBFULLNAME='Switch L4T maintainers' DEBEMAIL='noreply@users.noreply.github.com' dch --newversion '0.20.0-2ubuntu4.2+switchqt6.1' --distribution noble 'Build the existing Ubuntu security-patched SDDM package against Qt 6.'
sudo mk-build-deps -i -r -t 'apt-get -y --no-install-recommends' debian/control
# Build in the disposable CI runner. Do not install a display manager on the runner.
xvfb-run -a dpkg-buildpackage -b -us -uc 2>&1 | tee "$out/build.log"
cd "$work"
deb=$(find . -maxdepth 1 -name 'sddm_0.20.0-2ubuntu4.2+switchqt6.1_arm64.deb' -print -quit)
theme=$(find . -maxdepth 1 -name 'sddm-theme-maui_0.20.0-2ubuntu4.2+switchqt6.1_all.deb' -print -quit)
[[ -f "$deb" && -f "$theme" ]]
mkdir -p "$work/check"
dpkg-deb -x "$deb" "$work/check"
dpkg-deb -x "$theme" "$work/check"
for f in "$work/check/usr/bin/sddm" "$work/check/usr/bin/sddm-greeter" "$work/check/usr/lib/aarch64-linux-gnu/sddm/sddm-helper"; do
  ldd "$f" | tee -a "$out/ldd.txt"
  ldd "$f" | grep -q libQt6Core
  if ldd "$f" | grep -E 'libQt5|not found'; then exit 1; fi
done
dpkg-deb -f "$deb" Depends | tee "$out/depends.txt"
if grep -Eq 'libqt5|qml-module-qtquick2' "$out/depends.txt"; then exit 1; fi
# Unprivileged isolated Qt 6 greeter smoke test, never start actual SDDM/PAM.
export QML2_IMPORT_PATH="$work/check/usr/lib/aarch64-linux-gnu/qt6/qml"
export QT_QUICK_BACKEND=software
xvfb-run -a bash -c '
  set -e
  "$1/usr/bin/sddm-greeter" --test-mode --theme "$1/usr/share/sddm/themes/maui" >"$2/greeter.log" 2>&1 &
  p=$!; trap "kill $p 2>/dev/null || true" EXIT
  sleep 5; kill -0 "$p"
  xdotool search --onlyvisible --pid "$p" | tee "$2/windows.txt"
  if grep -E "module .* is not installed|failed to load|Component is not ready" "$2/greeter.log"; then exit 1; fi
' _ "$work/check" "$out"
cp "$deb" "$theme" "$out/"
(cd "$out"; sha256sum ./*.deb > SHA256SUMS)
