#!/usr/bin/python3
"""Create an X11-only candidate from verified, unmodified KDE 6.6.7 sources."""
from pathlib import Path
import shutil,sys,re
root=Path(sys.argv[1]);here=Path(__file__).resolve().parent
src=root/"src"
for f in ("x11keysender.h","x11keysender.cpp","inputlisteneritem.h","inputlisteneritem.cpp"):
 shutil.copyfile(here/f,src/f)
p=src/"main.cpp";s=p.read_text()
s=s.replace("#include <QtWaylandClient/private/qwaylandwindow_p.h>","#include <QTimer>\n#include <QScreen>")
s=s.replace('#include "qwaylandinputpanelshellintegration_p.h"','')
start=s.index("static bool initPanelIntegration(");end=s.index("\nint main(",start)
s=s[:start]+'''static bool initPanelIntegration(QWindow *window)
{
    if (!window || QGuiApplication::platformName() != QStringLiteral("xcb")) {
        qWarning() << "This Switch candidate is X11-only";
        return false;
    }
    window->setFlags(Qt::Tool | Qt::FramelessWindowHint | Qt::WindowStaysOnTopHint | Qt::WindowDoesNotAcceptFocus);
    window->setScreen(QGuiApplication::primaryScreen());
    window->setPosition(window->screen()->geometry().topLeft());
    window->create();
    window->setVisible(true);
    // Local Qt input focus for the virtual keyboard engine. Do not ask the
    // X11 window manager to move real keyboard focus away from the client.
    QWindowSystemInterface::handleFocusWindowChanged(window);
    QTimer::singleShot(150, window, [] { QGuiApplication::inputMethod()->show(); });
    return true;
}
'''+s[end:]
s=s.replace('    qputenv("QT_WAYLAND_INPUT_PANEL_TOPLEVEL", QByteArray("1"));','')
s=s.replace('#include <QGuiApplication>','#include <QGuiApplication>\n#include <QInputMethod>')
p.write_text(s)
p=src/"CMakeLists.txt";s=p.read_text()
s=re.sub(r"^ecm_add_qtwayland_client_protocol\(.*\)\n","",s,flags=re.M)
for f in ("inputmethod.cpp","inputmethod_p.h","inputplugin.cpp","inputplugin.h","qwaylandinputpanelshellintegration.cpp","qwaylandinputpanelshellintegration_p.h","qwaylandinputpanelsurface.cpp","qwaylandinputpanelsurface_p.h"):
 s=s.replace(f"    {f}\n","")
s=s.replace("    inputlisteneritem.h\n","    inputlisteneritem.h\n    x11keysender.cpp\n    x11keysender.h\n")
s=re.sub(r"^\s*(?:Qt::WaylandClient|Qt::WaylandClientPrivate|Wayland::Client)\s*$","",s,flags=re.M)
s += "\ntarget_link_libraries(plasma-keyboard PRIVATE X11::X11 X11::Xtst PkgConfig::XKBCOMMON)\n"
s=s.replace("add_executable(plasma-keyboard)","find_package(X11 REQUIRED COMPONENTS Xtst)\nfind_package(PkgConfig REQUIRED)\npkg_check_modules(XKBCOMMON REQUIRED IMPORTED_TARGET xkbcommon)\nadd_executable(plasma-keyboard)")
p.write_text(s)
# Close the standalone X11 panel when the user taps its own Hide key.
p=src/"qml/main.qml";s=p.read_text()
needle="            id: inputPanel\n"
assert s.count(needle)==1
s=s.replace(needle,needle+"""            property bool wasActivated: false
            onActiveChanged: {
                if (active) {
                    wasActivated = true;
                } else if (wasActivated) {
                    Qt.quit();
                }
            }
""")
p.write_text(s)
# Preserve upstream Breeze style and layout files. The manual candidate does not
# install autostart, replace Onboard, or claim Wayland support.
