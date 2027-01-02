# Nintendo Switch Ubuntu Noble power and fan indicator candidate

Candidate only; the active APT repository and physical device are not modified. The existing Switch Settings indicator stays unchanged and is always registered, even if an experimental standalone settings app is present. The candidate does not install or reference the new settings app.

## Profile display
Power and fan are independently selectable:
* Performance / Performans -> existing power model Perf_All (ID 5)
* Balanced / Dengeli -> existing power model Console (ID 0)
* Efficiency / Verimlilik -> existing power model Handheld (ID 1)
* Normal / Normal -> existing fan Console (ID 0)
* Cool / Serin -> existing fan Cool (ID 2)
* Quiet / Sessiz -> existing fan Handheld (ID 1)

These are only names and menus; the original stock configuration, kernel, firmware, fan curves, voltage and clock limits are preserved. Startup, reading and refresh cannot apply a profile. The automatic mode preference remains intact; it is changed only when clicked. Unrecognized current/configuration values are handled without switching modes. The existing NVIDIA polkit/backend is used only for an explicit selection. No force or automatic reboot is attempted.

The candidate modifies only `/usr/libexec/switch-bsp-indicator` (the existing custom wrapper) and the Debian version. The vendor indicator is loaded from the verified installed upstream file; its other settings behavior is preserved. The package includes no new vendor source files. Version 39 is a monotonic update of 38, built directly from the verified version 37 package.

Build from the exact signed repository version 37 package:
```
python3 source/rebuild_candidate.py /path/to/switch-bsp_5.1.2-37+24.04_all.deb out
```
Candidate artifact contains the original package with only the above two members changed. No maintainer hook is executed. Device test should use just the wrapper as session user, backing up the installed wrapper; do not install BSP or execute maintainer scripts simply to test this UI. Verify device state and functionality before release.
