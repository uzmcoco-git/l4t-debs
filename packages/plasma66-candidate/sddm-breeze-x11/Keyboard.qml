import QtQuick 2.15
import QtQuick.VirtualKeyboard 2.15
Item {
    implicitHeight: panel.height
    InputPanel {
        id: panel
        width: parent.width
    }
}
