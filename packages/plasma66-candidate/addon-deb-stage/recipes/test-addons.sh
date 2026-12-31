#!/usr/bin/env bash
set -euo pipefail
out=$(realpath -m "$1");mkdir "$out"
pfx=/opt/switch-plasma6;qt=$pfx/qt-6.10.3;wl=$pfx/wayland-1.26.0;kf=$pfx/kf6-6.24.1;p=$pfx/plasma-6.6.7;h=$pfx/plasma-helpers-6.6.7;e=$pfx/plasma-extras-6.6.7
d=$pfx/plasma-device-6.6.7;g=$pfx/gear-25.12.4;f=$pfx/gear-file-manager-25.12.4;s=$pfx/gear-support-qt6
unset LD_LIBRARY_PATH QT_PLUGIN_PATH QML2_IMPORT_PATH QML_IMPORT_PATH LD_PRELOAD
export PATH="$d/bin:$g/bin:$f/bin:$s/bin:$e/bin:$p/bin:$h/bin:$kf/bin:$qt/bin:$qt/libexec:$wl/bin:$PATH"
export QT_PLUGIN_PATH="$d/lib/qt6/plugins:$g/lib/qt6/plugins:$f/lib/qt6/plugins:$s/lib/qt6/plugins:$p/lib/qt6/plugins:$e/lib/qt6/plugins:$h/lib/qt6/plugins:$kf/lib/qt6/plugins:$qt/plugins"
export QML2_IMPORT_PATH="$d/lib/qt6/qml:$g/lib/qt6/qml:$f/lib/qt6/qml:$s/lib/qt6/qml:$p/lib/qt6/qml:$e/lib/qt6/qml:$h/lib/qt6/qml:$kf/lib/qt6/qml:$qt/qml"
export QML_IMPORT_PATH="$QML2_IMPORT_PATH"
export XDG_DATA_DIRS="$d/share:$g/share:$f/share:$s/share:$p/share:$e/share:$h/share:$kf/share:/usr/share"
mkdir -m700 "$out/smoke-home" "$out/smoke-runtime";mkdir "$out/fixture" "$out/extracted"
printf 'native fixture\n' > "$out/fixture/SwitchGearFixture.txt"
python3 - "$out" <<'PY'
import zipfile,pathlib,sys
p=pathlib.Path(sys.argv[1])
with zipfile.ZipFile(p/'gear-smoke.zip','w') as z:z.write(p/'fixture/SwitchGearFixture.txt','SwitchGearFixture.txt')
PY
cat > "$out/runtime.sh" <<'SMOKE'
#!/usr/bin/env bash
set -euo pipefail
p=$1;kf=$2;d=$3;g=$4;f=$5;out=$6
pids=();trap 'for pid in "${pids[@]}";do kill "$pid" 2>/dev/null || :;done' EXIT
"$kf/bin/kbuildsycoca6" --noincremental > "$out/sycoca.log" 2>&1
"$p/lib/libexec/kactivitymanagerd" > "$out/activity.log" 2>&1 & pids+=($!)
gdbus wait --session --timeout 15 org.kde.ActivityManager
"$p/lib/libexec/kglobalacceld" > "$out/globalaccel.log" 2>&1 & pids+=($!)
gdbus wait --session --timeout 15 org.kde.kglobalaccel
"$p/bin/kwin_x11" --replace > "$out/kwin.log" 2>&1 & pids+=($!)
gdbus wait --session --timeout 15 org.kde.KWin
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
for app in kcalc kate dolphin;do
 for i in $(seq 1 70);do
  if xdotool search --onlyvisible --class "$app" > "$out/$app-window.log" 2>/dev/null;then break;fi
  sleep .3
 done
 test -s "$out/$app-window.log"
done
kill -0 "$shell";kill -0 "$k";kill -0 "$a";kill -0 "$b"
echo 'Installed private DEBs: actual X11 desktop and panel, KScreen connected output, native KCalc/Kate/Dolphin windows, Konsole command, Ark archive extraction' | tee "$out/runtime-smoke.log"
SMOKE
HOME="$out/smoke-home" XDG_CONFIG_HOME="$out/smoke-home/.config" XDG_CACHE_HOME="$out/smoke-home/.cache" XDG_RUNTIME_DIR="$out/smoke-runtime" XDG_CONFIG_DIRS="$d/etc/xdg:$p/etc/xdg:$kf/etc/xdg:/etc/xdg" XDG_MENU_PREFIX=plasma- XDG_CURRENT_DESKTOP=KDE XDG_SESSION_TYPE=x11 xvfb-run -a -s '-screen 0 1280x720x24 +extension GLX +extension RANDR +extension COMPOSITE' env QT_QPA_PLATFORM=xcb QT_QPA_PLATFORMTHEME=kde LIBGL_ALWAYS_SOFTWARE=1 dbus-run-session -- bash "$out/runtime.sh" "$p" "$kf" "$d" "$g" "$f" "$out"
