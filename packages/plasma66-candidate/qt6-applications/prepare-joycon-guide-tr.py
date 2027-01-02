#!/usr/bin/python3
"""Add a vector Turkish controller guide without altering the original English image."""
from pathlib import Path
import sys, shutil
root=Path(sys.argv[1]);here=Path(__file__).resolve().parent
p=root/"usr/libexec/switch-bsp-indicator";s=p.read_text()
old='pix=QPixmap(str(VENDOR/"jc_map.png"))'
assert s.count(old)==1
s=s.replace(old,'pix=QPixmap(str(VENDOR/("jc_map_tr.svg" if self.language=="tr" else "jc_map.png")))')
compile(s,str(p),"exec");p.write_text(s)
dest=root/"usr/share/nvpmodel_indicator/jc_map_tr.svg";shutil.copyfile(here/"jc_map_tr.svg",dest);dest.chmod(0o644)
