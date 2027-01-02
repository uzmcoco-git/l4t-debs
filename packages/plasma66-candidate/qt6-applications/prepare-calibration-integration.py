#!/usr/bin/python3
"""Run after the PyQt6 applet patch; route calibration to the same login profile."""
from pathlib import Path
import sys
p=Path(sys.argv[1]);s=p.read_text()
changes={
 'self.joy_supported and shutil.which("kcmshell5")':'self.joy_supported and os.path.isfile("/usr/libexec/switch-joystick-qt6.py")',
 'self.launch([self.joy_helper,"calibrate","--notify"])':'self.launch(["/usr/bin/env","XDG_CONFIG_HOME="+str(pathlib.Path.home()/".config"),self.joy_helper,"calibrate","--notify"])',
 'self.launch([self.joy_helper,"reset","--notify"])':'self.launch(["/usr/bin/env","XDG_CONFIG_HOME="+str(pathlib.Path.home()/".config"),self.joy_helper,"reset","--notify"])'
}
for a,b in changes.items():
    assert s.count(a)==1,a
    s=s.replace(a,b)
compile(s,str(p),"exec");p.write_text(s)
