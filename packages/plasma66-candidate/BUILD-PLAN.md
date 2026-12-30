# Switch Ubuntu Noble ARM64 KDE LTS build lane
Target APT component: plasma66 (separate from the existing noble component).
Do not publish or enable it on the device until all required runtime/upgrade tests pass.
## Version lock
- Qt 6.10.3, published Qt module security patches, private Wayland SDK 1.26.0 for build-time client linkage. XCB stays the default.
- KDE Frameworks 6.24.1 maintenance release; ECM first.
- Plasma 6.6.7 LTS with KWin-X11. Do not replace NVIDIA 32.3 drivers, system Wayland, or L4T kernel during desktop build.
- KDE Gear 25.12.4 maintenance release matched to the LTS 25.12 line; use authenticated upstream source and independently derive dependencies.
## Stages
1. Native Ubuntu Noble ARM64 Qtbase and private Wayland repair, verified XCB/Xvfb and client SDK. Rebuild older Qt module artifacts against this accepted ABI.
2. ShaderTools, Svg, Declarative then QtTools, Qt5Compat, QtImageFormats, translations, Wayland client dependencies, Multimedia and other required modules. Keep one coherent ABI.
3. ECM, KF6 dependency tiers, PlasmaWaylandProtocols and libkscreen, KWin-X11, Plasma workspace/desktop, SDDM and required desktop modules. Build and stage real packages, no fake dependencies. 
4. Gear daily apps: KCalc, Kate/KWrite, Konsole, Dolphin, Ark, Gwenview, Okular; Spectacle comes from Plasma. Audit and stage the remaining Gear package groups separately as selectable apps. No GParted.
5. Derive ELF dependencies from the actual files; split runtime/dev packages; retain source/licensing notices. Offline arm64 install simulation must not replace existing L4T BSP or the NVIDIA userspace stack. X11 graphical smoke test, then cloned SD Switch Lite hardware tests.
6. Produce a signed plasma66 Packages index only after verified package outputs. Keep existing noble entries and packages byte-identical; component must be opt-in. Separate main/publish approval.
No complete Plasma/Gear DEBs yet. This is a candidate build lane, not the production APT component.
