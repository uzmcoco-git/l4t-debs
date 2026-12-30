#!/usr/bin/env bash
set -euo pipefail
if [ "$#" -ne 2 ]; then
    printf '%s\n' "usage: $0 original.deb output.deb" >&2
    exit 2
fi
src=$(readlink -f -- "$1")
out=$(realpath -m -- "$2")
[ ! -e "$out" ]
cd -- "$(dirname -- "$0")"
printf '%s  %s\n' b46038cd0433e1700b7492a885ad84c66c68c355596058a02368145d400ebb97 "$src" | sha256sum -c -
[ "$(dpkg-deb -f "$src" Package)" = switch-l4t-configs ]
[ "$(dpkg-deb -f "$src" Version)" = 1.5-19+24.04 ]
[ "$(dpkg-deb -f "$src" Architecture)" = all ]
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
dpkg-deb -R "$src" "$tmp/package"
(cd "$tmp/package"; md5sum -c DEBIAN/md5sums)
install -m 755 r2c "$tmp/package/usr/bin/r2c"
python3 - "$tmp/package" <<'PY'
import hashlib
from pathlib import Path
import sys
root=Path(sys.argv[1])
policy=root/'usr/share/polkit-1/actions/org.switchroot.r2c.policy'
data=policy.read_text()
find='    <message>Authentication is required to run the r2c utility</message>'
assert data.count(find)==1
policy.write_text(data.replace(find,find+'\n    <message xml:lang="tr">Yeniden başlatma aracını çalıştırmak için kimlik doğrulama gerekiyor.</message>'))
control=root/'DEBIAN/control'
text=control.read_text()
assert text.count('Version: 1.5-19+24.04\n')==1 and text.count('Depends: yad, libhidapi-hidraw0, imagemagick\n')==1
text=text.replace('Version: 1.5-19+24.04\n','Version: 1.5-20+24.04\n').replace('Depends: yad, libhidapi-hidraw0, imagemagick\n','Depends: yad, libhidapi-hidraw0, imagemagick, python3\n')
text=text.replace(' - Switchroot wallpaper\n',' - Switchroot wallpaper\n - Reboot 2 Config with a bilingual, single-screen target list\n')
files=sorted(p for p in root.rglob('*') if p.is_file() and not p.is_symlink() and 'DEBIAN' not in p.relative_to(root).parts)
size=sum((p.stat().st_size+1023)//1024 for p in files)
import re
text=re.sub(r'^Installed-Size: \d+$','Installed-Size: '+str(size),text,flags=re.M)
control.write_text(text)
(root/'DEBIAN/md5sums').write_text(''.join(hashlib.md5(p.read_bytes()).hexdigest()+'  '+p.relative_to(root).as_posix()+'\n' for p in files))
PY
# Keep timestamps stable for reproducible candidate bytes with the same dpkg/xz versions.
export SOURCE_DATE_EPOCH=1798657200
find "$tmp/package" -exec touch -h -d "@$SOURCE_DATE_EPOCH" {} +
dpkg-deb --root-owner-group -Zxz -z6 --build "$tmp/package" "$out"
