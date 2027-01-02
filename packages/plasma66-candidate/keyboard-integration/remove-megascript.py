#!/usr/bin/python3
"""Remove just the L4T Megascript launcher from the existing configs DEB."""
from pathlib import Path
import sys
r=Path(sys.argv[1]);p=r/"DEBIAN/control";s=p.read_text()
assert "Package: switch-l4t-configs\n" in s
assert s.count("Version: 1.5-30+24.04")==1
p.write_text(s.replace("Version: 1.5-30+24.04","Version: 1.5-31+24.04").replace("  - L4T Megascript App\n",""))
paths={"usr/share/applications/L4T-Megascript.desktop","usr/share/icons/L4T-Megascript.png"}
for x in paths:
    f=r/x
    assert f.is_file() and not f.is_symlink(),x
    f.unlink()
m=r/"DEBIAN/md5sums";lines=m.read_text().splitlines()
filtered=[x for x in lines if x.split(maxsplit=1)[-1] not in paths]
assert len(lines)-len(filtered)==2
m.write_text("\n".join(filtered)+"\n")
