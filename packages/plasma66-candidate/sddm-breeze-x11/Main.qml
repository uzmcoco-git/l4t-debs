/* SPDX-License-Identifier: GPL-2.0-or-later
 * Switch SDDM X11 theme, using the Plasma wallpaper and native Qt input method.
 */
import QtQuick 2.15

Rectangle {
    id: root
    width: 1280; height: 720
    color: "#142725"
    property int sessionIndex: Math.max(0, sessionModel.lastIndex)
    property string statusText: ""
    function label(en, tr) { return Qt.locale().name.startsWith("tr") ? tr : en }
    property bool keyboardRequested: false
    function toggleKeyboard() {
        if (keyboardRequested) {
            keyboardRequested = false
            Qt.inputMethod.hide()
        } else {
            keyboardRequested = true
            password.forceActiveFocus()
            Qt.inputMethod.show()
        }
    }
    function authenticate() {
        if (users.currentItem && users.currentItem.accountName !== "") {
            Qt.inputMethod.hide()
            keyboardRequested = false
            sddm.login(users.currentItem.accountName, password.text, sessionIndex)
        }
    }
    Image {
        anchors.fill: parent
        source: "/opt/switch-plasma6/plasma-6.6.7/share/wallpapers/Next/contents/images/5120x2880.png"
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }
    Rectangle { anchors.fill: parent; color: "#36000000" }
    Connections {
        target: sddm
        function onLoginFailed() { root.statusText = root.label("Login failed", "Giriş başarısız"); password.clear(); password.forceActiveFocus() }
        function onLoginSucceeded() { password.clear(); root.statusText = "" }
        function onInformationMessage(message) { root.statusText = message }
    }
    Shortcut {
        sequence: "Launch (9)"
        context: Qt.WindowShortcut
        autoRepeat: false
        enabled: keyboard.status === Loader.Ready
        onActivated: root.toggleKeyboard()
    }
    Item {
        id: content
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: keyboard.top }
        Text {
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 14 }
            text: Qt.formatTime(new Date(), "hh:mm")
            color: "white"; font.pixelSize: 27
            Timer { interval: 15000; repeat: true; running: true; onTriggered: parent.text = Qt.formatTime(new Date(), "hh:mm") }
            visible: !root.keyboardRequested
        }
        Column {
            anchors.centerIn: parent
            width: 340; spacing: 14
            ListView {
                id: users
                width: parent.width; height: 170
                model: userModel
                currentIndex: Math.max(0, userModel.lastIndex)
                clip: true; orientation: ListView.Horizontal
                snapMode: ListView.SnapOneItem
                highlightRangeMode: ListView.StrictlyEnforceRange
                interactive: count > 1
                delegate: Item {
                    width: users.width; height: users.height
                    property string accountName: model.name
                    property string fullName: model.realName || model.name
                    Column {
                        anchors.centerIn: parent; spacing: 9
                        Rectangle {
                            width: 116; height: 116; radius: 12
                            anchors.horizontalCenter: parent.horizontalCenter
                            color: "#a030373a"; border.width: 1; border.color: "#a0ffffff"
                            Image { anchors.fill: parent; anchors.margins: 2; source: model.icon; fillMode: Image.PreserveAspectCrop }
                        }
                        Text { text: fullName; color: "white"; font.pixelSize: 23; anchors.horizontalCenter: parent.horizontalCenter }
                    }
                }
                onCurrentIndexChanged: if (password) password.clear()
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter; spacing: 7
                Rectangle {
                    width: 254; height: 40; radius: 5; color: "#fcfcfc"; border.width: 2; border.color: password.activeFocus ? "#3daee9" : "#7d878b"
                    TextInput {
                        id: password
                        anchors.fill: parent; anchors.margins: 9
                        echoMode: TextInput.Password
                        inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                        font.pixelSize: 17; color: "#232629"; focus: true; clip: true
                        selectByMouse: true
                        onAccepted: root.authenticate()
                    }
                    Text { anchors.verticalCenter: parent.verticalCenter; anchors.left: parent.left; anchors.leftMargin: 10; color: "#656b70"; text: root.label("Password", "Parola"); font.pixelSize: 16; visible: password.text.length === 0 && !password.activeFocus }
                }
                Rectangle {
                    width: 42; height: 40; radius: 5; color: "#fcfcfc"
                    Text { anchors.centerIn: parent; text: "›"; font.pixelSize: 32; color: "#232629" }
                    MouseArea { anchors.fill: parent; onClicked: root.authenticate() }
                }
            }
            Text { text: root.statusText; color: "white"; font.pixelSize: 14; width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap }
        }
        Row {
            anchors { left: parent.left; bottom: parent.bottom; margins: 14 }
            spacing: 8
            Rectangle {
                width: 120; height: 36; radius: 5; color: "#ac262d30"
                visible: keyboard.status === Loader.Ready
                Text { anchors.centerIn: parent; text: root.label("Keyboard", "Klavye"); color: "white"; font.pixelSize: 14 }
                MouseArea { anchors.fill: parent; onClicked: root.toggleKeyboard() }
            }
            Rectangle {
                width: 125; height: 36; radius: 5; color: "#ac262d30"; visible: users.count > 1
                Text { anchors.centerIn: parent; text: root.label("Switch user", "Kullanıcı değiştir"); color: "white"; font.pixelSize: 14 }
                MouseArea { anchors.fill: parent; onClicked: users.currentIndex = (users.currentIndex + 1) % users.count }
            }
        }
        Row {
            anchors { right: parent.right; bottom: parent.bottom; margins: 14 }
            spacing: 8
            ListView {
                id: sessions
                width: 210; height: 36; clip: true; interactive: false
                model: sessionModel; currentIndex: root.sessionIndex
                orientation: ListView.Horizontal
                highlightRangeMode: ListView.StrictlyEnforceRange
                delegate: Rectangle {
                    width: sessions.width; height: 36; radius: 5; color: "#ac262d30"
                    Text { anchors.fill: parent; anchors.margins: 7; text: model.name; color: "white"; elide: Text.ElideRight; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; font.pixelSize: 13 }
                    MouseArea { anchors.fill: parent; onClicked: if (sessions.count > 1) root.sessionIndex = (root.sessionIndex + 1) % sessions.count }
                }
            }
            Rectangle {
                width: 86; height: 36; radius: 5; color: "#ac262d30"; visible: sddm.canReboot
                Text { anchors.centerIn: parent; text: root.label("Restart", "Yeniden başlat"); color: "white"; font.pixelSize: 14 }
                MouseArea { anchors.fill: parent; onClicked: sddm.reboot() }
            }
            Rectangle {
                width: 86; height: 36; radius: 5; color: "#ac262d30"; visible: sddm.canPowerOff
                Text { anchors.centerIn: parent; text: root.label("Shut down", "Kapat"); color: "white"; font.pixelSize: 14 }
                MouseArea { anchors.fill: parent; onClicked: sddm.powerOff() }
            }
        }
    }
    Loader {
        id: keyboard
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: root.keyboardRequested && item ? item.implicitHeight : 0
        visible: height > 0
        source: "Keyboard.qml"
        onStatusChanged: if (status === Loader.Error) root.keyboardRequested = false
    }
    Component.onCompleted: password.forceActiveFocus()
}
