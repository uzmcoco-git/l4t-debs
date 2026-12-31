#!/usr/bin/env bash
set -euo pipefail
out=$(realpath -m "$1");mkdir "$out"
pfx=/opt/switch-plasma6;qt=$pfx/qt-6.10.3;wl=$pfx/wayland-1.26.0;kf=$pfx/kf6-6.24.1;p=$pfx/plasma-6.6.7;h=$pfx/plasma-helpers-6.6.7;e=$pfx/plasma-extras-6.6.7
d=$pfx/plasma-device-6.6.7;g=$pfx/gear-25.12.4;f=$pfx/gear-file-manager-25.12.4;s=$pfx/gear-support-qt6;m=$pfx/gear-media-25.12.4;c=$pfx/plasma-accessories-6.6.7; sp=$pfx/plasma-spectacle-6.6.7; di=$pfx/plasma-discover-6.6.7
unset LD_LIBRARY_PATH QT_PLUGIN_PATH QML2_IMPORT_PATH QML_IMPORT_PATH LD_PRELOAD
export PATH="$di/bin:$sp/bin:$c/bin:$m/bin:$d/bin:$g/bin:$f/bin:$s/bin:$e/bin:$p/bin:$h/bin:$kf/bin:$qt/bin:$qt/libexec:$wl/bin:$PATH"
export QT_PLUGIN_PATH="$di/lib/qt6/plugins:$sp/lib/qt6/plugins:$c/lib/qt6/plugins:$m/lib/qt6/plugins:$d/lib/qt6/plugins:$g/lib/qt6/plugins:$f/lib/qt6/plugins:$s/lib/qt6/plugins:$p/lib/qt6/plugins:$e/lib/qt6/plugins:$h/lib/qt6/plugins:$kf/lib/qt6/plugins:$qt/plugins"
export QML2_IMPORT_PATH="$di/lib/qt6/qml:$sp/lib/qt6/qml:$c/lib/qt6/qml:$m/lib/qt6/qml:$d/lib/qt6/qml:$g/lib/qt6/qml:$f/lib/qt6/qml:$s/lib/qt6/qml:$p/lib/qt6/qml:$e/lib/qt6/qml:$h/lib/qt6/qml:$kf/lib/qt6/qml:$qt/qml"
export QML_IMPORT_PATH="$QML2_IMPORT_PATH"
export XDG_DATA_DIRS="$di/share:$sp/share:$c/share:$m/share:$d/share:$g/share:$f/share:$s/share:$p/share:$e/share:$h/share:$kf/share:/usr/share"
mkdir -m700 "$out/smoke-home" "$out/smoke-runtime";mkdir "$out/fixture" "$out/extracted"
printf 'native fixture\n' > "$out/fixture/SwitchGearFixture.txt"
python3 - "$out" <<'PY'
import zipfile,pathlib,sys
p=pathlib.Path(sys.argv[1])
with zipfile.ZipFile(p/'gear-smoke.zip','w') as z:z.write(p/'fixture/SwitchGearFixture.txt','SwitchGearFixture.txt')
PY
python3 - "$out" <<'PY'
import pathlib,sys,zipfile,struct,zlib
p=pathlib.Path(sys.argv[1])
with zipfile.ZipFile(p/'archive-fixture.zip','w') as z:z.writestr('fixture.txt','Native archive fixture\n')
def chunk(tag,data):
 return struct.pack('>I',len(data))+tag+data+struct.pack('>I',zlib.crc32(tag+data)&0xffffffff)
w,h=320,200;pix=b''.join(b'\0'+bytes([40,160,210])*w for _ in range(h))
(p/'SwitchGwenviewFixture.png').write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',w,h,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(pix))+chunk(b'IEND',b''))
txt=b'BT /F1 24 Tf 60 140 Td (Switch Native PDF) Tj ET'
objs=[b'<< /Type /Catalog /Pages 2 0 R >>',b'<< /Type /Pages /Kids [3 0 R] /Count 1 >>',b'<< /Type /Page /Parent 2 0 R /MediaBox [0 0 400 200] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>',b'<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',b'<< /Length '+str(len(txt)).encode()+b' >>\nstream\n'+txt+b'\nendstream']
data=b'%PDF-1.4\n';offsets=[0]
for i,obj in enumerate(objs,1):offsets.append(len(data));data+=str(i).encode()+b' 0 obj\n'+obj+b'\nendobj\n'
start=len(data);data+=b'xref\n0 6\n0000000000 65535 f \n'+b''.join(f'{o:010} 00000 n \n'.encode() for o in offsets[1:])+b'trailer\n<< /Size 6 /Root 1 0 R >>\nstartxref\n'+str(start).encode()+b'\n%%EOF\n'
(p/'SwitchOkularFixture.pdf').write_bytes(data)
PY

cat > "$out/discover-smoke.sh" <<'DISCOVER_SMOKE'
#!/usr/bin/env bash
set -euo pipefail
device=$1;out=$2
"$device/bin/plasma-discover" --version |tee "$out/discover-version.log";grep -F '6.6.7' "$out/discover-version.log"
"$device/bin/plasma-discover" --listbackends 2>&1 |tee "$out/discover-backends.log"
for backend in packagekit flatpak fwupd kns;do grep -i -F "$backend" "$out/discover-backends.log";done
# Start only the requested Ubuntu package backend in a disposable guest, never
# a Discover update/install operation.
"$device/bin/plasma-discover" --backends packagekit-backend > "$out/discover-runtime.log" 2>&1 & app=$!
trap 'kill "$app" 2>/dev/null || :;wait "$app" 2>/dev/null || :' EXIT
# Qt may use org.kde.discover or discover rather than the executable name
# in WM_CLASS. Verify a real, mapped application window owned by this PID.
: > "$out/discover-window.log"
for i in $(seq 1 120);do
 kill -0 "$app"
 while read -r wid;do
  [[ -n "$wid" ]] || continue
  props=$(xprop -id "$wid" WM_CLASS _NET_WM_NAME _NET_WM_PID 2>/dev/null || :)
  geom=$(xwininfo -id "$wid" 2>/dev/null || :)
  if grep -iq 'discover' <<<"$props" && grep -Eq "_NET_WM_PID.*= $app$" <<<"$props" &&
     grep -q 'Map State: IsViewable' <<<"$geom" &&
     awk '/Width:/{w=$2}/Height:/{h=$2}END{exit !(w>=320 && h>=240)}' <<<"$geom";then
   printf '%s\n%s\n%s\n' "$wid" "$props" "$geom" > "$out/discover-window.log"
   break
  fi
 done < <(xdotool search --onlyvisible --pid "$app" 2>/dev/null || :)
 [[ ! -s "$out/discover-window.log" ]] || break
 sleep .3
done
if [[ ! -s "$out/discover-window.log" ]];then
 xwininfo -root -tree > "$out/discover-window-tree.log" || :
 cat "$out/discover-runtime.log" >&2
 exit 1
fi
cat "$out/discover-window.log";kill -0 "$app"
echo 'Native Discover Ubuntu PackageKit backend and real visible window; compiled Flatpak, fwupd, KNS also listed' |tee "$out/runtime-smoke.log"
DISCOVER_SMOKE
cat > "$out/runtime.sh" <<'SMOKE'
#!/usr/bin/env bash
set -euo pipefail
p=$1;kf=$2;d=$3;g=$4;f=$5;out=$6;m=$7;c=$8
pids=();trap 'for pid in "${pids[@]}";do kill "$pid" 2>/dev/null || :;done' EXIT
"$kf/bin/kbuildsycoca6" --noincremental > "$out/sycoca.log" 2>&1
"$p/lib/libexec/kactivitymanagerd" > "$out/activity.log" 2>&1 & pids+=($!)
gdbus wait --session --timeout 15 org.kde.ActivityManager
"$p/lib/libexec/kglobalacceld" > "$out/globalaccel.log" 2>&1 & pids+=($!)
gdbus wait --session --timeout 15 org.kde.kglobalaccel
"$p/bin/kwin_x11" --replace > "$out/kwin.log" 2>&1 & pids+=($!)
gdbus wait --session --timeout 15 org.kde.KWin
"$c/lib/libexec/xdg-desktop-portal-kde" > "$out/private-portal.log" 2>&1 & portal=$!;pids+=($portal)
gdbus wait --session --timeout 20 org.freedesktop.impl.portal.desktop.kde
gdbus call --session --dest org.freedesktop.impl.portal.desktop.kde --object-path /org/freedesktop/portal/desktop --method org.freedesktop.impl.portal.Settings.Read org.freedesktop.appearance color-scheme | tee "$out/portal-setting.log"
"$p/bin/plasmashell" --replace > "$out/plasmashell.log" 2>&1 & shell=$!;pids+=($shell)
gdbus wait --session --timeout 30 org.kde.plasmashell
for i in $(seq 1 90);do
 kill -0 "$shell"
 for w in $(xprop -root _NET_CLIENT_LIST | grep -oE '0x[0-9a-f]+');do xprop -id "$w" _NET_WM_WINDOW_TYPE WM_CLASS WM_NAME;done > "$out/desktop-windows.log"
 if grep -q '_NET_WM_WINDOW_TYPE_DESKTOP' "$out/desktop-windows.log" && grep -q '_NET_WM_WINDOW_TYPE_DOCK' "$out/desktop-windows.log";then break;fi
 sleep .5
done
grep -F '_NET_WM_WINDOW_TYPE_DESKTOP' "$out/desktop-windows.log";grep -F '_NET_WM_WINDOW_TYPE_DOCK' "$out/desktop-windows.log"
timeout 25 "$d/bin/kscreen-console" outputs | tee "$out/kscreen.log";grep -E 'Connected:[[:space:]]+true' "$out/kscreen.log"
for app in kcalc konsole kate kwrite ark; do
 "$g/bin/$app" --version | tee "$out/$app-version.log"
 grep -F '25.12.4' "$out/$app-version.log"
done
"$f/bin/dolphin" --version | tee "$out/dolphin-version.log";grep -F '25.12.4' "$out/dolphin-version.log"
timeout 20 "$g/bin/konsole" --nofork -e /bin/sh -c 'printf "native-konsole-ok\n" > "$1"' sh "$out/konsole-command.log"
grep -Fx native-konsole-ok "$out/konsole-command.log"
timeout 30 "$g/bin/ark" --batch --destination "$out/extracted" "$out/gear-smoke.zip" > "$out/ark-runtime.log" 2>&1
cmp "$out/fixture/SwitchGearFixture.txt" "$out/extracted/SwitchGearFixture.txt"
"$g/bin/kcalc" > "$out/kcalc-runtime.log" 2>&1 & k=$!;pids+=($k)
"$g/bin/kate" "$out/fixture/SwitchGearFixture.txt" > "$out/kate-runtime.log" 2>&1 & a=$!;pids+=($a)
"$f/bin/dolphin" "$out/fixture" > "$out/dolphin-runtime.log" 2>&1 & b=$!;pids+=($b)
"$m/bin/gwenview" "$out/SwitchGwenviewFixture.png" > "$out/gwenview-runtime.log" 2>&1 & pids+=($!)
"$m/bin/okular" "$out/SwitchOkularFixture.pdf" > "$out/okular-runtime.log" 2>&1 & pids+=($!)
# Verify the live owning process of each actual visible window; launchers can fork.
for app in kcalc kate dolphin gwenview okular;do
 case "$app" in kcalc|kate) expect="$g/bin/$app";; dolphin) expect="$f/bin/$app";; *) expect="$m/bin/$app";; esac
 for i in $(seq 1 100);do
  if xdotool search --onlyvisible --class "$app" > "$out/$app-window.log" 2>/dev/null;then break;fi
  sleep .3
 done
 test -s "$out/$app-window.log"
 good=0
 for win in $(cat "$out/$app-window.log");do
  pid=$(xdotool getwindowpid "$win" 2>/dev/null || :)
  if [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" && [[ $(readlink -f "/proc/$pid/exe") == "$expect" ]];then
   xprop -id "$win" WM_CLASS WM_NAME _NET_WM_PID | tee "$out/$app-live-window.log"
   pids+=("$pid");good=1;break
  fi
 done
 [[ "$good" -eq 1 ]]
done
sp=/opt/switch-plasma6/plasma-spectacle-6.6.7
"$sp/bin/spectacle" --version | tee "$out/spectacle-version.log"
grep -F '6.6.7' "$out/spectacle-version.log"
timeout 30 "$sp/bin/spectacle" -b -f -n -o "$out/spectacle-capture.png" > "$out/spectacle-runtime.log" 2>&1
python3 - "$out/spectacle-capture.png" <<'PY'
from PIL import Image
import sys
im=Image.open(sys.argv[1]);assert im.size==(1280,720) and len(im.getcolors(1280*720))>2
print('Installed native Spectacle captured real X11 desktop at 1280x720')
PY
echo 'Installed Spectacle native screenshot passed' | tee "$out/spectacle-capture.log"
bash "$out/discover-smoke.sh" /opt/switch-plasma6/plasma-discover-6.6.7 "$out"
mkdir -p "$HOME/.themes";ln -s "$c/share/themes/Breeze" "$HOME/.themes/Breeze"
GTK_THEME=Breeze "$c/lib/libexec/gtk3_preview" > "$out/gtk-preview.log" 2>&1 & gtkpid=$!;pids+=($gtkpid)
for i in $(seq 1 70);do
 kill -0 "$gtkpid"
 if xdotool search --onlyvisible --pid "$gtkpid" > "$out/gtk-window.log" 2>/dev/null;then break;fi
 sleep .3
done
test -s "$out/gtk-window.log";kill -0 "$gtkpid";kill -0 "$shell";kill -0 "$portal"
# Actual installed Bluetooth and volume QML modules available; their native models
# were separately tested in the immutable source CI runs, no adapter used here.
test -f "$c/lib/qt6/qml/org/kde/plasma/private/bluetooth/qmldir"
test -f "$d/lib/qt6/qml/org/kde/plasma/private/volume/qmldir"
echo 'Installed private DEBs: X11 desktop/panel, KScreen, private portal settings, live KCalc/Kate/Dolphin/Gwenview/Okular windows, GTK preview, Konsole command, Ark archive extraction' | tee "$out/runtime-smoke.log"
SMOKE
HOME="$out/smoke-home" XDG_CONFIG_HOME="$out/smoke-home/.config" XDG_CACHE_HOME="$out/smoke-home/.cache" XDG_RUNTIME_DIR="$out/smoke-runtime" XDG_CONFIG_DIRS="$di/etc/xdg:$sp/etc/xdg:$c/etc/xdg:$m/etc/xdg:$d/etc/xdg:$p/etc/xdg:$kf/etc/xdg:/etc/xdg" XDG_MENU_PREFIX=plasma- XDG_CURRENT_DESKTOP=KDE XDG_SESSION_TYPE=x11 xvfb-run -a -s '-screen 0 1280x720x24 +extension GLX +extension RANDR +extension COMPOSITE' env QT_QPA_PLATFORM=xcb QT_QPA_PLATFORMTHEME=kde LIBGL_ALWAYS_SOFTWARE=1 dbus-run-session -- bash "$out/runtime.sh" "$p" "$kf" "$d" "$g" "$f" "$out" "$m" "$c"

