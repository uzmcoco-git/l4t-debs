#!/usr/bin/python3
"""Adapt an extracted switch-joystick-mouse_1.2-5_all.deb, without publishing."""
from pathlib import Path
import sys,shutil
root=Path(sys.argv[1]); here=Path(__file__).resolve().parent
f=root/"usr/bin/switch-joystick-calibration";s=f.read_text()
start=s.index("def calibrate(selection=None):");end=s.index("\ndef notification_language(",start)
assert 'kcmshell5' in s[start:end]
s=s[:start]+'''def calibrate(selection=None):
    import runpy
    module = runpy.run_path("/usr/libexec/switch-joystick-qt6.py")
    return module["calibrate"](globals(), selection)
'''+s[end:]
compile(s,str(f),"exec");f.write_text(s)
dest=root/"usr/libexec/switch-joystick-qt6.py";dest.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(here/"switch-joystick-qt6.py",dest);dest.chmod(0o644)
c=root/"DEBIAN/control";s=c.read_text();assert "Version: 1.2-5" in s;s=s.replace("Version: 1.2-5","Version: 1.2-6")
lines=s.splitlines()
for i,line in enumerate(lines):
    if line.startswith("Depends: "):
        lines[i]=line+", python3-pyqt6";break
else:lines.insert(3,"Depends: python3-pyqt6")
c.write_text("\n".join(lines)+"\n")
# Build only after checking exact original package and recomputing md5sums/Installed-Size.
