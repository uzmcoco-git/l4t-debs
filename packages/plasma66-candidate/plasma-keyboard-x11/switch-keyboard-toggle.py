#!/usr/bin/python3
"""Explicitly enabled X11 keyboard shortcut, no key logging, no keymap changes."""
import fcntl
import os
import pathlib
import re
import select
import signal
import subprocess
import sys
import time
from Xlib import X, display

def main():
    if os.geteuid() == 0 or os.environ.get("KDE_SESSION_VERSION") != "6" or os.environ.get("XDG_SESSION_TYPE") != "x11":
        return 1
    compatible = pathlib.Path("/proc/device-tree/compatible")
    if not compatible.is_file() or b"nintendo" not in compatible.read_bytes().lower():
        return 1
    runtime = pathlib.Path(os.environ["XDG_RUNTIME_DIR"])
    if not runtime.is_dir() or runtime.stat().st_uid != os.geteuid():
        return 1
    fd = os.open(runtime / "switch-plasma-keyboard-x11.lock", os.O_RDWR | os.O_CREAT | os.O_NOFOLLOW | os.O_CLOEXEC, 0o600)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        return 0
    keymap = subprocess.check_output(["/usr/bin/xmodmap", "-pke"], text=True)
    matches = re.findall(r"(?m)^keycode\s+(\d+)\s+=\s+XF86Launch9(?:\s|$)", keymap)
    if len(matches) != 1:
        print("Keyboard shortcut unavailable", file=sys.stderr)
        return 1
    key = int(matches[0])
    d = display.Display()
    root = d.screen().root
    masks = [0, X.LockMask, X.Mod2Mask, X.LockMask | X.Mod2Mask]
    errors = []
    for mask in masks:
        root.grab_key(key, mask, False, X.GrabModeAsync, X.GrabModeAsync, onerror=lambda err, req: errors.append(err))
    d.sync()
    if errors:
        print("Keyboard key already assigned; existing shortcut retained", file=sys.stderr)
        d.close()
        return 1
    prefix = pathlib.Path(__file__).resolve().parents[1]
    env = dict(os.environ, QT_QPA_PLATFORM="xcb")
    for name, rel in (("QT_PLUGIN_PATH", "lib/qt6/plugins"), ("QML2_IMPORT_PATH", "lib/qt6/qml"), ("QML_IMPORT_PATH", "lib/qt6/qml"), ("XDG_DATA_DIRS", "share")):
        env[name] = str(prefix / rel) + ":" + env.get(name, "")
    child = None
    running = True
    def stop(*_):
        nonlocal running
        running = False
    def close_child():
        nonlocal child
        if child is not None and child.poll() is None:
            child.terminate()
            try:
                child.wait(timeout=2)
            except subprocess.TimeoutExpired:
                child.kill()
                child.wait()
        child = None
    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    pressed = False
    last = 0.0
    print("Plasma keyboard shortcut ready", flush=True)
    try:
        while running:
            if child is not None and child.poll() is not None:
                child = None
            if not d.pending_events():
                select.select([d.fileno()], [], [], 0.25)
            while d.pending_events():
                event = d.next_event()
                if event.type == X.KeyRelease and event.detail == key:
                    pressed = False
                if event.type != X.KeyPress or event.detail != key or pressed:
                    continue
                pressed = True
                now = time.monotonic()
                if now - last < 0.7:
                    continue
                last = now
                if child is not None and child.poll() is None:
                    close_child()
                else:
                    child = subprocess.Popen([str(prefix / "bin/plasma-keyboard")], env=env, close_fds=True)
    finally:
        close_child()
        d.close()
        os.close(fd)
    return 0

if __name__ == "__main__":
    sys.exit(main())
