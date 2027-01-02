#!/usr/bin/python3
"""Add only the Switch OSK key to the native lock-screen keyboard toggle."""
from pathlib import Path
import sys
p=Path(sys.argv[1]);s=p.read_text()
old='''        VirtualKeyboardLoader {
            id: inputPanel
'''
new='''        // Switch + (XF86Launch9): use the lock screen's own trusted input
        // panel. Never start an external keyboard or change authentication.
        Shortcut {
            sequence: "Launch (9)"
            context: Qt.WindowShortcut
            autoRepeat: false
            enabled: inputPanel.status === Loader.Ready && mainBlock.enabled && mainStack.currentItem === mainBlock
            onActivated: {
                lockScreenRoot.uiVisible = true;
                mainBlock.mainPasswordBox.forceActiveFocus();
                inputPanel.showHide();
            }
        }

'''+old
assert s.count(old)==1 and 'sequence: "Launch (9)"' not in s
p.write_text(s.replace(old,new,1))
