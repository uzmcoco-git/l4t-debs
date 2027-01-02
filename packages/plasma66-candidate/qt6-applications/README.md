# Qt 6 application port (candidate, not ready for deployment)

Baseline: switch-bsp 5.1.2-46+24.04 and switch-l4t-configs 1.5-28+24.04 from main. Their published SHA256 digests are 2196cb65462b0dedea07a94f2ed6819da445ab32e8e3a5a35f48a1c85a2223de and 331274ce5b52a70393f21160c977c21d618220b8474f23e1c34fdd1b3b1aca58.

Apply patches inside extracted matching packages with `patch -p1`. These convert widget imports, enum scoping and event loops, without altering privileged helpers, bootstack or telemetry logic. Use Noble system `python3-pyqt6` (and `python3-pyqt6.qtsvg` for switch-bsp); do not mix system PyQt6 with the private Plasma Qt runtime. Keep old GTK/non-Qt tools unchanged.

Local x86_64 isolated PyQt6 6.6.1 tests passed: tray TR/EN mock, rendered R2C and mock boot selection, rendered Tegra normal panel. The tray test expects the patched files under `port/`; it never calls device privileged helpers. R2C `--render` uses MockBackend. Tegra `--render` uses read-only counters only.

Remaining gates: actual ARM64 Switch X11 test, native joystick calibration replacement for kcmshell5, Qt6 SDDM + theme and PAM/autologin test, complete device dpkg reverse-dependency audit and exact apt removal simulation. No Qt5 packages may be removed until these pass. Maintain fallback and IMG backup. No main publication.
