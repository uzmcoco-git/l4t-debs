#!/usr/bin/python3
"""Adapt the existing tested switch-kde 1.0-19 package, not a new package."""
from pathlib import Path
import hashlib
import sys
r=Path(sys.argv[1]);p=r/"DEBIAN/control";s=p.read_text()
assert "Package: switch-kde\n" in s
assert s.count("Version: 1.0-19+24.04")==1 and s.count(", onboard,")==1
p.write_text(s.replace("Version: 1.0-19+24.04","Version: 1.0-20+24.04").replace(", onboard,",", onboard | switch-plasma66-keyboard-x11,"))
a=r/"etc/xdg/autostart/onboard-autostart-switch.desktop"
s=a.read_text();assert "Exec=onboard " in s
if "TryExec=" not in s:
    s=s.replace("Exec=onboard ","TryExec=/usr/bin/onboard\nExec=onboard ",1)
a.write_text(s)
m=r/"DEBIAN/md5sums";rel=str(a.relative_to(r))
lines=m.read_text().splitlines()
assert sum(x.split(maxsplit=1)[-1]==rel for x in lines)==1
m.write_text("\n".join(hashlib.md5(a.read_bytes()).hexdigest()+"  "+rel if x.split(maxsplit=1)[-1]==rel else x for x in lines)+"\n")
