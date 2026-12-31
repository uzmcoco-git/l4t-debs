#!/usr/bin/env bash
set -euo pipefail
out=$(realpath -m "$1");mkdir "$out"
prefix=/opt/switch-plasma6
qt=$prefix/qt-6.10.3;wl=$prefix/wayland-1.26.0;kf=$prefix/kf6-6.24.1;plasma=$prefix/plasma-6.6.7;helpers=$prefix/plasma-helpers-6.6.7;extras=$prefix/plasma-extras-6.6.7
unset LD_LIBRARY_PATH QT_PLUGIN_PATH QML2_IMPORT_PATH QML_IMPORT_PATH LD_PRELOAD
export PATH="$extras/bin:$plasma/bin:$helpers/bin:$kf/bin:$qt/bin:$qt/libexec:$wl/bin:$PATH"
export QT_PLUGIN_PATH="$plasma/lib/qt6/plugins:$extras/lib/qt6/plugins:$helpers/lib/qt6/plugins:$kf/lib/qt6/plugins:$qt/plugins" QML2_IMPORT_PATH="$plasma/lib/qt6/qml:$extras/lib/qt6/qml:$helpers/lib/qt6/qml:$kf/lib/qt6/qml:$qt/qml" QML_IMPORT_PATH="$plasma/lib/qt6/qml:$extras/lib/qt6/qml:$helpers/lib/qt6/qml:$kf/lib/qt6/qml:$qt/qml" XDG_DATA_DIRS="$plasma/share:$extras/share:$helpers/share:$kf/share:/usr/share"
mkdir -m700 "$out/smoke-home" "$out/smoke-runtime"
"$plasma/bin/kwin_x11" --version | tee "$out/kwin-version.log"
grep -F '6.6.7' "$out/kwin-version.log"
cat > "$out/desktop-smoke.sh" <<'SMOKE'
#!/usr/bin/env bash
set -euo pipefail
plasma=$1;kf=$2;out=$3
pids=()
cleanup(){ for p in "${pids[@]}";do kill "$p" 2>/dev/null || :;done;for p in "${pids[@]}";do wait "$p" 2>/dev/null || :;done; }
trap cleanup EXIT
"$plasma/bin/plasmashell" --version | tee "$out/plasmashell-version.log"
"$plasma/bin/systemsettings" --version | tee "$out/systemsettings-version.log"
grep -F 6.6.7 "$out/plasmashell-version.log";grep -F 6.6.7 "$out/systemsettings-version.log"
"$kf/bin/kbuildsycoca6" --noincremental > "$out/sycoca-runtime.log" 2>&1
"$plasma/lib/libexec/kactivitymanagerd" > "$out/activity-runtime.log" 2>&1 & pids+=($!)
gdbus wait --session --timeout 15 org.kde.ActivityManager
"$plasma/lib/libexec/kglobalacceld" > "$out/globalaccel-runtime.log" 2>&1 & pids+=($!)
gdbus wait --session --timeout 15 org.kde.kglobalaccel
"$plasma/bin/kwin_x11" --replace > "$out/kwin-runtime.log" 2>&1 & pids+=($!)
gdbus wait --session --timeout 15 org.kde.KWin
"$plasma/bin/plasmashell" --replace > "$out/plasmashell-runtime.log" 2>&1 & shell=$!;pids+=($shell)
gdbus wait --session --timeout 30 org.kde.plasmashell
# Actual native X11 desktop and panel EWMH window types.
for i in $(seq 1 90);do
 kill -0 "$shell"
 for w in $(xprop -root _NET_CLIENT_LIST | grep -oE '0x[0-9a-f]+');do xprop -id "$w" _NET_WM_WINDOW_TYPE WM_CLASS WM_NAME;done > "$out/desktop-windows.log"
 if grep -q '_NET_WM_WINDOW_TYPE_DESKTOP' "$out/desktop-windows.log" && grep -q '_NET_WM_WINDOW_TYPE_DOCK' "$out/desktop-windows.log";then break;fi
 sleep .5
done
cat "$out/desktop-windows.log"
grep -F '_NET_WM_WINDOW_TYPE_DESKTOP' "$out/desktop-windows.log"
grep -F '_NET_WM_WINDOW_TYPE_DOCK' "$out/desktop-windows.log"
"$plasma/bin/systemsettings" > "$out/systemsettings-runtime.log" 2>&1 & settings=$!;pids+=($settings)
for i in $(seq 1 60);do
 kill -0 "$settings"
 if xdotool search --onlyvisible --class systemsettings > "$out/systemsettings-window.log" 2>/dev/null;then break;fi
 sleep .5
done
test -s "$out/systemsettings-window.log"
kill -0 "$shell";kill -0 "$settings"
echo 'Native Plasma Desktop shell produces X11 desktop and panel and System Settings visible window' | tee "$out/runtime-smoke.log"
SMOKE
HOME="$out/smoke-home" XDG_CONFIG_HOME="$out/smoke-home/.config" XDG_CACHE_HOME="$out/smoke-home/.cache" XDG_RUNTIME_DIR="$out/smoke-runtime" XDG_CONFIG_DIRS="$plasma/etc/xdg:$kf/etc/xdg:/etc/xdg" XDG_MENU_PREFIX=plasma- XDG_CURRENT_DESKTOP=KDE XDG_SESSION_TYPE=x11 dbus-run-session -- xvfb-run -a -s '-screen 0 1280x720x24 +extension GLX +extension RANDR +extension COMPOSITE' env QT_QPA_PLATFORM=xcb LIBGL_ALWAYS_SOFTWARE=1 bash "$out/desktop-smoke.sh" "$plasma" "$kf" "$out"
