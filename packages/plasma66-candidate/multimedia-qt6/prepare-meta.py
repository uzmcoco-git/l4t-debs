#!/usr/bin/python3
"""Update original switch-multimedia metapackage after native Qt6 apps are validated."""
from pathlib import Path
import sys
root=Path(sys.argv[1]);control=root/"DEBIAN/control";s=control.read_text()
assert "Package: switch-multimedia" in s and "Version: 1.1-1+24.04" in s
assert "Depends: mpv, smplayer, smplayer-themes, yt-dlp, libwidevinecdm0" in s
s=s.replace("Version: 1.1-1+24.04","Version: 1.1-2+24.04")
s=s.replace("Depends: mpv, smplayer, smplayer-themes, yt-dlp, libwidevinecdm0","Depends: switch-plasma66-haruna, switch-plasma66-elisa")
s=s.replace("Description: Metapackage for all Nintendo Switch Multimedia Packages","Description: Nintendo Switch multimedia for Plasma 6\n Native Qt6 Haruna and Elisa, with libmpv runtime only. Browser DRM is managed\n by the selected browser, not the multimedia metapackage.")
control.write_text(s)
for f in ("preinst","postrm"):
 p=root/"DEBIAN"/f
 if p.exists():p.unlink()
post=root/"DEBIAN/postinst"
post.write_text("""#!/bin/sh
set -e
# Release only the legacy diversion owned by this exact package;
# never overwrite an existing conflicting file.
if [ "$1" = configure ]; then
 p=/usr/share/metainfo/smplayer.appdata.xml
 if [ "$(dpkg-divert --listpackage "$p")" = switch-multimedia ]; then
   dpkg-divert --package switch-multimedia --remove --rename --divert "$p.orig" "$p"
 fi
fi
exit 0
""");post.chmod(0o755)
readme=root/"usr/share/doc/switch-multimedia/README.Debian"
readme.write_text("Switch Multimedia for Plasma 6\n\nHaruna: video, using current libmpv and the Switch FFmpeg/VAAPI stack.\nElisa: music, using Qt6 Multimedia.\nThe mpv command-line player and yt-dlp are no longer required; Haruna retains libmpv only.\nWidevine is no longer forced; Chrome ARM64 supplies its own CDM.\nExisting browser data and player configurations are not removed.\n")
