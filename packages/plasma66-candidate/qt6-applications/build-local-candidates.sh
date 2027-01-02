#!/bin/bash
set -euo pipefail
# Input files are exact published, verified packages; use only the given output directory.
[[ $# == 4 ]] || { echo "usage: $0 BSP.deb CONFIGS.deb JOYSTICK.deb OUT"; exit 2; }
bsp=$(realpath "$1"); configs=$(realpath "$2"); joy=$(realpath "$3"); mkdir -p "$4"; out=$(realpath "$4")
here=$(cd "$(dirname "$0")" && pwd)
[[ $(dpkg-deb -f "$bsp" Version) == 5.1.2-46+24.04 && $(dpkg-deb -f "$configs" Version) == 1.5-28+24.04 && $(dpkg-deb -f "$joy" Version) == 1.2-5 ]]
echo "2196cb65462b0dedea07a94f2ed6819da445ab32e8e3a5a35f48a1c85a2223de  $bsp" |sha256sum -c -
echo "331274ce5b52a70393f21160c977c21d618220b8474f23e1c34fdd1b3b1aca58  $configs" |sha256sum -c -
echo "95aa4512ff98e281905fd30346cb56946fb7adf8647adcc52741c7d907b85768  $joy" |sha256sum -c -
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
for n in bsp configs joy; do dpkg-deb -R "${!n}" "$work/$n"; done
# No firmware or kernel payload is modified. Assert the complete bootstack tree before/after.
(cd "$work/bsp"; find opt/switchroot -type f -print0 |sort -z|xargs -0 sha256sum) > "$work/boot-before"
(cd "$work/bsp"; patch --batch --forward -p1 <"$here/switch-bsp-indicator.patch")
(cd "$work/configs"; patch --batch --forward -p1 <"$here/switch-r2c-qt.patch"; patch --batch --forward -p1 <"$here/switch-tegra-stats.patch")
python3 "$here/prepare-calibration-integration.py" "$work/bsp/usr/libexec/switch-bsp-indicator"
python3 "$here/prepare-joycon-guide-tr.py" "$work/bsp"
python3 "$here/prepare-r2c-auth-localization.py" "$work/configs/usr/libexec/switch-r2c-qt"
python3 "$here/../qt6-joystick/prepare.py" "$work/joy"
python3 - "$work" <<'PY'
from pathlib import Path
import sys
w=Path(sys.argv[1])
for n,old,new in [('bsp','5.1.2-46+24.04','5.1.2-48+24.04'),('configs','1.5-28+24.04','1.5-30+24.04')]:
 p=w/n/'DEBIAN/control';s=p.read_text();assert f'Version: {old}' in s
 p.write_text(s.replace(f'Version: {old}',f'Version: {new}').replace('python3-pyqt5','python3-pyqt6'))
p=w/'bsp/DEBIAN/postinst';s=p.read_text()
assert s.startswith('#!/bin/bash\n') and 'Extracting kernel modules and firmware' in s
# The boot/module payload is byte-identical to the exact tested 46 package.
# Only that upgrade may skip boot copying and module replacement.
p.write_text(s.replace('#!/bin/bash\n','''#!/bin/bash
if [[ "${1:-}" = configure && ( "${2:-}" = 5.1.2-46+24.04 || "${2:-}" = 5.1.2-47+24.04 ) ]]; then
    echo "switch-bsp: Qt6 frontend-only upgrade; existing bootstack and kernel preserved."
    exit 0
fi
''',1))
PY
(cd "$work/bsp"; find opt/switchroot -type f -print0 |sort -z|xargs -0 sha256sum) > "$work/boot-after"
cmp "$work/boot-before" "$work/boot-after"
for n in bsp configs joy; do
  root="$work/$n"
  size=$(du -sk --exclude=DEBIAN "$root"|cut -f1)
  python3 - "$root/DEBIAN/control" "$size" <<'PY'
from pathlib import Path
import sys,re
p=Path(sys.argv[1]);s=p.read_text()
if re.search(r'^Installed-Size:',s,re.M):s=re.sub(r'^Installed-Size:.*$',f'Installed-Size: {sys.argv[2]}',s,flags=re.M)
else:s=s.replace('\nVersion:',f'\nInstalled-Size: {sys.argv[2]}\nVersion:',1)
p.write_text(s)
PY
  (cd "$root"; find . -path './DEBIAN' -prune -o -type f -print0 |sort -z|xargs -0 md5sum |sed 's|  \./|  |') > "$root/DEBIAN/md5sums"
  package=$(sed -n 's/^Package: //p' "$root/DEBIAN/control")
  version=$(sed -n 's/^Version: //p' "$root/DEBIAN/control")
  arch=$(sed -n 's/^Architecture: //p' "$root/DEBIAN/control")
  dpkg-deb --root-owner-group -b "$root" "$out/${package}_${version}_${arch}.deb"
done
(cd "$out"; sha256sum ./*.deb > SHA256SUMS)
