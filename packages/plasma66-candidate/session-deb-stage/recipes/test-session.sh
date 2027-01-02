#!/usr/bin/env bash
set -euo pipefail
out=$(realpath -m "$1");mkdir "$out"
export HOME="$out/home" XDG_RUNTIME_DIR="$out/runtime"
mkdir -m700 "$HOME" "$XDG_RUNTIME_DIR";mkdir -p "$HOME/.config" "$HOME/.local/share"
printf 'original Plasma 5 config sentinel\n' > "$HOME/.config/kdeglobals"
printf 'original panel sentinel\n' > "$HOME/.config/plasma-org.kde.plasma.desktop-appletsrc"
printf 'existing data sentinel\n' > "$HOME/.local/share/unchanged.txt"
sha256sum "$HOME/.config/kdeglobals" "$HOME/.config/plasma-org.kde.plasma.desktop-appletsrc" "$HOME/.local/share/unchanged.txt" > "$out/legacy-before.log"
cat > "$out/session-test.sh" <<'SMOKE'
#!/usr/bin/env bash
set -euo pipefail
out=$1
pfx=/opt/switch-plasma6;p=$pfx/plasma-6.6.7
pipewire > "$out/pipewire.log" 2>&1 & pw=$!
for i in $(seq 1 40);do
 if pw-cli info 0 > "$out/pipewire-info.log" 2>/dev/null;then break;fi
 kill -0 "$pw";sleep .2
done
test -s "$out/pipewire-info.log"
export LIBGL_ALWAYS_SOFTWARE=1 QT_LOGGING_RULES='org.kde.startup.debug=true'
/usr/bin/switch-plasma66-x11 > "$out/startplasma.log" 2>&1 & launcher=$!
trap 'kill "$launcher" "$pw" 2>/dev/null || :; wait "$launcher" "$pw" 2>/dev/null || :' EXIT
for i in $(seq 1 180);do
 kill -0 "$launcher"
 {
  for w in $(xprop -root _NET_CLIENT_LIST | grep -oE '0x[0-9a-f]+' || :);do xprop -id "$w" _NET_WM_WINDOW_TYPE WM_CLASS WM_NAME _NET_WM_PID;done
 } > "$out/desktop-windows.log"
 if grep -q '_NET_WM_WINDOW_TYPE_DESKTOP' "$out/desktop-windows.log" && grep -q '_NET_WM_WINDOW_TYPE_DOCK' "$out/desktop-windows.log";then break;fi
 sleep 1
done
grep -F '_NET_WM_WINDOW_TYPE_DESKTOP' "$out/desktop-windows.log";grep -F '_NET_WM_WINDOW_TYPE_DOCK' "$out/desktop-windows.log"
# Determine the real owning process of the native shell and use its fresh bus.
pid=''
for w in $(xdotool search --onlyvisible --class plasmashell);do
 candidate=$(xdotool getwindowpid "$w" 2>/dev/null || :)
 if [[ "$candidate" =~ ^[0-9]+$ && $(readlink -f "/proc/$candidate/exe") == "$p/bin/plasmashell" ]];then pid=$candidate;break;fi
done
[[ "$pid" =~ ^[0-9]+$ && $(readlink -f "/proc/$pid/exe") == "$p/bin/plasmashell" ]]
python3 - "$pid" "$out" <<'PY'
import os,pathlib,sys
pid,out=sys.argv[1:];e=dict(x.split(b'=',1) for x in pathlib.Path('/proc/'+pid+'/environ').read_bytes().split(b'\0') if b'=' in x)
home=os.environ['HOME'].encode()
assert e[b'XDG_CONFIG_HOME']==home+b'/.config/switch-plasma66'
assert e[b'XDG_DATA_HOME']==home+b'/.local/share/switch-plasma66'
assert e[b'KDE_SESSION_VERSION']==b'6'
assert e[b'XDG_SESSION_TYPE']==b'x11'
(pathlib.Path(out)/'session-bus.private').write_bytes(e[b'DBUS_SESSION_BUS_ADDRESS'])
(pathlib.Path(out)/'private-profile.log').write_text('KDE_SESSION_VERSION=6, isolated candidate config/data, X11, private session bus\n')
PY
export DBUS_SESSION_BUS_ADDRESS=$(cat "$out/session-bus.private")
rm "$out/session-bus.private"
gdbus wait --session --timeout 15 org.kde.KWin
gdbus wait --session --timeout 15 org.kde.ksmserver
gdbus wait --session --timeout 15 org.kde.kded6
gdbus wait --session --timeout 15 org.kde.plasmashell
# Require an actual internal tray containment, not just a panel window.
for i in $(seq 1 40); do
  cfg="$HOME/.config/switch-plasma66/plasma-org.kde.plasma.desktop-appletsrc"
  if [[ -s "$cfg" ]] && grep -Fq 'plugin=org.kde.plasma.systemtray' "$cfg" && grep -Fq 'plugin=org.kde.plasma.networkmanagement' "$cfg" && grep -Fq 'plugin=org.kde.plasma.volume' "$cfg"; then break; fi
  sleep 1
done
grep -F 'plugin=org.kde.plasma.systemtray' "$cfg"
grep -F 'plugin=org.kde.plasma.networkmanagement' "$cfg"
grep -F 'plugin=org.kde.plasma.volume' "$cfg"
! grep -E 'KPackageStructure.*(systemtray|private.systemtray)|Unknown containment type.*systemtray' "$out/startplasma.log"
echo 'Native Plasma 6 tray, network and volume instantiated despite legacy Plasma 5 metadata' > "$out/tray-isolation.log"

gdbus wait --session --timeout 20 org.kde.kglobalaccel
gdbus wait --session --timeout 20 org.freedesktop.portal.Desktop
gdbus call --session --dest org.freedesktop.portal.Desktop --object-path /org/freedesktop/portal/desktop --method org.freedesktop.portal.Settings.Read org.freedesktop.appearance color-scheme | tee "$out/portal-frontend-setting.log"
grep -F uint32 "$out/portal-frontend-setting.log"
gdbus wait --session --timeout 15 org.freedesktop.impl.portal.desktop.kde
gdbus call --session --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus --method org.freedesktop.DBus.GetConnectionUnixProcessID org.kde.kglobalaccel | tee "$out/globalaccel-owner.log"
accelpid=$(grep -oE "[0-9]+" "$out/globalaccel-owner.log" |tail -1)
accel_exe=$(readlink -f "/proc/$accelpid/exe")
[[ "$accel_exe" == "$p/lib/libexec/kglobalacceld" || "$accel_exe" == "$p/bin/kwin_x11" ]]
gdbus introspect --session --dest org.kde.kglobalaccel --object-path /kglobalaccel > "$out/globalaccel-interface.log"
grep -F org.kde.KGlobalAccel "$out/globalaccel-interface.log" || grep -i -F org.kde.kglobalaccel "$out/globalaccel-interface.log"
gdbus call --session --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus --method org.freedesktop.DBus.ListNames > "$out/session-bus-names.log"
grep -F 'Using classic boot' "$out/startplasma.log"
# Start a real app with the same private profile and Qt6 paths, preserving existing profile.
python3 - "$pid" "$out" <<'PY'
import subprocess,os,pathlib,sys
pid,out=sys.argv[1:];e=dict(x.split('=',1) for x in pathlib.Path('/proc/'+pid+'/environ').read_bytes().decode().split('\0') if '=' in x)
with open(pathlib.Path(out)/'systemsettings.log','w') as f:
 p=subprocess.Popen(['/opt/switch-plasma6/plasma-6.6.7/bin/systemsettings'],env=e,stdout=f,stderr=subprocess.STDOUT)
 pathlib.Path(out,'settings-pid.private').write_text(str(p.pid))
PY
for i in $(seq 1 75);do
 if xdotool search --onlyvisible --class systemsettings > "$out/settings-window.log" 2>/dev/null;then break;fi
 sleep .4
done
test -s "$out/settings-window.log";w=$(head -1 "$out/settings-window.log");spid=$(xdotool getwindowpid "$w")
[[ $(readlink -f "/proc/$spid/exe") == "$p/bin/systemsettings" ]]
xprop -id "$w" WM_CLASS WM_NAME _NET_WM_PID > "$out/settings-live-window.log"
kill "$spid" 2>/dev/null || :
rm -f "$out/settings-pid.private"
# Invoke the actual installed Spectacle in the real candidate session environment.
python3 - "$pid" "$out" <<'PY'
import os,pathlib,subprocess,sys
from PIL import Image
pid,out=sys.argv[1:]
e=dict(x.split('=',1) for x in pathlib.Path('/proc/'+pid+'/environ').read_bytes().decode().split('\0') if '=' in x)
assert '/opt/switch-plasma6/plasma-spectacle-6.6.7/bin' in e['PATH'].split(':')
capture=pathlib.Path(out)/'session-spectacle.png'
with open(pathlib.Path(out)/'spectacle-runtime.log','w') as f:
 subprocess.run(['/opt/switch-plasma6/plasma-spectacle-6.6.7/bin/spectacle','-b','-f','-n','-o',str(capture)],env=e,stdout=f,stderr=subprocess.STDOUT,timeout=30,check=True)
im=Image.open(capture);assert im.size==(1280,720) and len(im.getcolors(1280*720))>2
pathlib.Path(out,'spectacle-capture.log').write_text('Actual Spectacle screenshot in private Plasma X11 session 1280x720 passed\n')
PY
# Launch only Discover's read-only Home view with the actual plasmashell environment.
python3 - "$pid" "$out" <<'PYDISC'
import os,pathlib,subprocess,sys,time,re
pid,out=sys.argv[1:];out=pathlib.Path(out)
e=dict(x.split('=',1) for x in pathlib.Path('/proc/'+pid+'/environ').read_bytes().decode().split('\0') if '=' in x)
app='/opt/switch-plasma6/plasma-discover-6.6.7/bin/plasma-discover'
assert str(pathlib.Path(app).parent) in e['PATH'].split(':')
b=subprocess.check_output([app,'--listbackends'],env=e,stderr=subprocess.STDOUT,text=True,timeout=30)
(out/'discover-backends.log').write_text(b);assert all(x in b for x in ('packagekit-backend','flatpak-backend','fwupd-backend','kns-backend'))
with (out/'discover-runtime.log').open('w') as f:
 proc=subprocess.Popen([app,'--backends','packagekit-backend'],env=e,stdout=f,stderr=subprocess.STDOUT)
 try:
  for i in range(120):
   assert proc.poll() is None
   rows=subprocess.run(['xdotool','search','--onlyvisible','--pid',str(proc.pid)],env=e,capture_output=True,text=True).stdout.split()
   for w in rows:
    props=subprocess.run(['xprop','-id',w,'WM_CLASS','_NET_WM_NAME','_NET_WM_PID'],env=e,capture_output=True,text=True).stdout
    geom=subprocess.run(['xwininfo','-id',w],env=e,capture_output=True,text=True).stdout
    width=re.search(r'Width:\s*(\d+)',geom);height=re.search(r'Height:\s*(\d+)',geom)
    if 'discover' in props.lower() and re.search(r'_NET_WM_PID.*= '+str(proc.pid)+r'$',props,re.M) and 'Map State: IsViewable' in geom and width and height and int(width[1])>=320 and int(height[1])>=240:
     (out/'discover-window.log').write_text(props+geom);break
   if (out/'discover-window.log').exists():break
   time.sleep(.3)
  assert (out/'discover-window.log').exists()
 finally:
  proc.terminate();proc.wait(timeout=15)
PYDISC
# Request only ordinary logout in this isolated CI session, never shutdown/reboot.
timeout 50 gdbus call --session --dest org.kde.Shutdown --object-path /Shutdown --method org.kde.Shutdown.logout > "$out/logout.log"
for i in $(seq 1 60);do
 if ! kill -0 "$launcher" 2>/dev/null;then break;fi
 sleep 1
done
if kill -0 "$launcher" 2>/dev/null;then echo 'Native logout did not terminate private session' >&2;exit 1;fi
wait "$launcher"
sha256sum -c "$out/legacy-before.log" | tee "$out/legacy-preserved.log"
test -f "$HOME/.config/switch-plasma66/startkderc"
grep -F 'systemdBoot=false' "$HOME/.config/switch-plasma66/startkderc"
echo 'Actual upstream startplasma-x11 classic startup, private Plasma6 profile, desktop and panel, System Settings and normal logout passed; legacy profile unchanged; private portal frontend, native global shortcuts service and PipeWire server passed' | tee "$out/session-smoke.log"
SMOKE
xvfb-run -a -s '-screen 0 1280x720x24 +extension GLX +extension RANDR +extension COMPOSITE' bash "$out/session-test.sh" "$out"

