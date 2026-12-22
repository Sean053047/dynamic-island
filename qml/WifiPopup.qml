import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami

// Wi-Fi networks in range, shown from the Wi-Fi quick button (right-click): click one to connect.
// A saved or open network connects straight away; a new secured one asks for its password here.
PanelMenu {
    id: popup

    // [{ssid, signal, security, secure, active, saved}] from WifiNetworks.networks.
    property var networks: []
    // The network being connected to.
    property string busy: ""
    property bool powered: true
    property string message: ""
    // The most it may take: the list scrolls inside it.
    property real maxHeight: 360
    // The new secured network the password field is open for.
    property string asking: ""
    // The password field needs the keyboard while it's open.
    readonly property bool wantsKeyboard: visible && asking !== ""
    readonly property bool typing: wantsKeyboard && passwordField.text !== ""
    // Whether connectTo can join this security without System Settings (WifiNetworks.canJoin).
    property var canJoin: security => true
    signal connectRequested(string ssid, string password)
    signal rescanRequested()
    signal powerRequested()
    signal settingsRequested()

    padding: 12
    width: 300
    onAboutToShow: {
        message = ""
        asking = ""
        rescanRequested()
    }
    onAskingChanged: {
        passwordField.text = ""
        // The password row going away: the keys go back to the list, and through it to the panel.
        if (asking === "")
            popup.forceActiveFocus()
    }

    function pick(n) {
        message = ""
        if (n.active)
            return
        if (n.saved || !n.secure) {
            asking = ""
            connectRequested(n.ssid, "")
        } else if (!canJoin(n.security)) {
            message = "Join " + n.ssid + " from Wi-Fi settings (it needs a sign-in this can't do)"
        } else {
            asking = asking === n.ssid ? "" : n.ssid
        }
    }
    function join() {
        if (passwordField.text === "")
            return
        connectRequested(asking, passwordField.text)
        asking = ""
    }
    // Signal 0-100 as Breeze's four bars.
    function signalIcon(s) {
        return "network-wireless-signal-" + (s >= 75 ? "excellent" : s >= 50 ? "good" : s >= 25 ? "ok" : "weak")
    }

    contentItem: Column {
        spacing: 4
        Item {
            width: popup.availableWidth
            height: header.implicitHeight
            Text {
                id: header
                text: "WI-FI NETWORKS"
                color: palette.placeholderText
                font.pixelSize: 11
                font.weight: Font.DemiBold
                font.letterSpacing: 0.6
            }
        }
        Text {
            objectName: "wifiOff"
            visible: !popup.powered
            text: "Wi-Fi is off"
            color: palette.placeholderText
            font.pixelSize: 12
        }
        Text {
            objectName: "wifiNone"
            visible: popup.powered && popup.networks.length === 0
            text: "Looking for networks…"
            color: palette.placeholderText
            font.pixelSize: 12
        }
        ListView {
            id: list
            objectName: "wifiList"
            visible: popup.powered && popup.networks.length > 0
            width: popup.availableWidth
            // About eight rows, then it scrolls.
            height: Math.min(contentHeight, Math.max(72, popup.maxHeight - 2 * popup.padding - 90))
            clip: true
            interactive: contentHeight > height
            model: popup.powered ? popup.networks : []
            QQC.ScrollBar.vertical: QQC.ScrollBar { policy: QQC.ScrollBar.AsNeeded }
            delegate: Column {
                id: row
                required property var modelData
                required property int index
                readonly property bool busy: popup.busy === modelData.ssid
                width: list.width
                Rectangle {
                    objectName: "wifiNetwork" + row.index
                    width: parent.width
                    height: 36
                    radius: 8
                    color: rowArea.containsMouse && popup.busy === "" && !row.modelData.active ? palette.button : "transparent"
                    Kirigami.Icon {
                        id: bars
                        anchors.left: parent.left
                        anchors.leftMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        width: 18
                        height: 18
                        source: popup.signalIcon(row.modelData.signal)
                        fallback: "network-wireless"
                        color: row.modelData.active ? palette.accent : palette.windowText
                        isMask: true
                    }
                    Text {
                        anchors.left: bars.right
                        anchors.leftMargin: 10
                        anchors.right: lock.left
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.modelData.ssid
                        color: palette.windowText
                        font.pixelSize: 13
                        font.weight: row.modelData.active ? Font.DemiBold : Font.Normal
                        elide: Text.ElideRight
                    }
                    Kirigami.Icon {
                        id: lock
                        visible: row.modelData.secure
                        anchors.right: stateText.left
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        width: visible ? 12 : 0
                        height: 12
                        source: "object-locked"
                        color: palette.placeholderText
                        isMask: true
                    }
                    Text {
                        id: stateText
                        objectName: "wifiState" + row.index
                        anchors.right: parent.right
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.busy ? "Connecting…" : row.modelData.active ? "Connected" : row.modelData.saved ? "Saved" : ""
                        color: row.modelData.active ? palette.accent : palette.placeholderText
                        font.pixelSize: 12
                    }
                    MouseArea {
                        id: rowArea
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: popup.busy === ""
                        cursorShape: row.modelData.active ? Qt.ArrowCursor : Qt.PointingHandCursor
                        onClicked: popup.pick(row.modelData)
                    }
                }
                // The password for a new secured network, right under it.
                Row {
                    visible: popup.asking === row.modelData.ssid
                    height: visible ? 40 : 0
                    spacing: 6
                    leftPadding: 6
                    topPadding: 4
                    QQC.TextField {
                        objectName: "wifiPassword" + row.index
                        width: row.width - joinButton.width - 18
                        placeholderText: "Password"
                        echoMode: TextInput.Password
                        text: passwordField.text
                        onTextEdited: passwordField.text = text
                        onAccepted: popup.join()
                        Component.onCompleted: if (visible) forceActiveFocus()
                        onVisibleChanged: if (visible) forceActiveFocus()
                    }
                    QQC.Button {
                        id: joinButton
                        objectName: "wifiJoin"
                        text: "Join"
                        enabled: passwordField.text !== ""
                        onClicked: popup.join()
                    }
                }
            }
        }
        // Holds the password typed in whichever row is asking.
        TextInput { id: passwordField; visible: false }
        Text {
            objectName: "wifiMessage"
            visible: popup.message !== ""
            width: popup.availableWidth
            text: popup.message
            color: "#ff6b6b"
            font.pixelSize: 12
            wrapMode: Text.Wrap
        }
        Row {
            spacing: 14
            topPadding: 2
            LinkText {
                objectName: "wifiPower"
                visible: !popup.powered
                text: "Turn on"
                onClicked: popup.powerRequested()
            }
            LinkText {
                objectName: "wifiSettings"
                text: "Wi-Fi settings…"
                onClicked: popup.settingsRequested()
            }
        }
    }

    component LinkText: Text {
        signal clicked()
        color: palette.accent
        font.pixelSize: 12
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.clicked()
        }
    }
}
