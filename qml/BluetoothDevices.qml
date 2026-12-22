import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami

// Paired Bluetooth devices, shown from the Bluetooth quick button (right-click): click one to
// connect it, or a connected one to disconnect it. Connected ones show their battery.
PanelMenu {
    id: popup

    // [{path, name, icon, connected, battery (-1 unknown)}] from BluetoothWatcher.paired.
    property var devices: []
    // The path being connected or disconnected; its row says so and the others wait.
    property string busy: ""
    property bool powered: true
    // The last thing that went wrong, shown under the list.
    property string message: ""
    signal connectRequested(string path)
    signal disconnectRequested(string path)
    signal powerRequested()
    signal settingsRequested()

    padding: 12
    width: 280
    onAboutToShow: message = ""

    contentItem: Column {
        spacing: 6
        Text {
            text: "BLUETOOTH DEVICES"
            color: palette.placeholderText
            font.pixelSize: 11
            font.weight: Font.DemiBold
            font.letterSpacing: 0.6
        }
        Text {
            objectName: "btOff"
            visible: !popup.powered
            text: "Bluetooth is off"
            color: palette.placeholderText
            font.pixelSize: 12
        }
        Text {
            objectName: "btNone"
            visible: popup.powered && popup.devices.length === 0
            text: "No paired devices"
            color: palette.placeholderText
            font.pixelSize: 12
        }
        Repeater {
            model: popup.powered ? popup.devices : []
            delegate: Rectangle {
                id: row
                required property var modelData
                required property int index
                readonly property bool busy: popup.busy === modelData.path
                objectName: "btDevice" + index
                width: popup.availableWidth
                height: 40
                radius: 8
                color: rowArea.containsMouse && popup.busy === "" ? palette.button : "transparent"

                Kirigami.Icon {
                    id: icon
                    anchors.left: parent.left
                    anchors.leftMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18
                    height: 18
                    source: row.modelData.icon || "bluetooth"
                    fallback: "bluetooth"
                    color: row.modelData.connected ? palette.accent : palette.windowText
                    isMask: true
                }
                Column {
                    anchors.left: icon.right
                    anchors.leftMargin: 10
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3
                    Item {
                        width: parent.width
                        height: nameText.implicitHeight
                        Text {
                            id: nameText
                            width: parent.width - stateText.implicitWidth - 8
                            text: row.modelData.name
                            color: palette.windowText
                            font.pixelSize: 13
                            font.weight: row.modelData.connected ? Font.DemiBold : Font.Normal
                            elide: Text.ElideRight
                        }
                        Text {
                            id: stateText
                            objectName: "btBattery" + row.index
                            anchors.right: parent.right
                            text: row.busy ? (row.modelData.connected ? "Disconnecting…" : "Connecting…")
                                : !row.modelData.connected ? "Connect"
                                : row.modelData.battery >= 0 ? row.modelData.battery + "%" : "Connected"
                            color: !row.busy && row.modelData.connected && row.modelData.battery >= 0 && row.modelData.battery <= 15 ? "#ff6b6b"
                                 : !row.busy && !row.modelData.connected ? palette.accent : palette.placeholderText
                            font.pixelSize: 12
                            font.features: { "tnum": 1 }
                        }
                    }
                    // How full, when a connected device says.
                    Rectangle {
                        visible: row.modelData.connected && row.modelData.battery >= 0
                        width: parent.width
                        height: 3
                        radius: 1.5
                        color: palette.button
                        Rectangle {
                            width: parent.width * Math.max(0, Math.min(100, row.modelData.battery)) / 100
                            height: parent.height
                            radius: parent.radius
                            color: row.modelData.battery <= 15 ? "#ff6b6b" : "#30d158"
                        }
                    }
                }
                MouseArea {
                    id: rowArea
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: popup.busy === ""
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        popup.message = ""
                        if (row.modelData.connected)
                            popup.disconnectRequested(row.modelData.path)
                        else
                            popup.connectRequested(row.modelData.path)
                    }
                }
            }
        }
        Text {
            objectName: "btMessage"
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
                objectName: "btPower"
                visible: !popup.powered
                text: "Turn on"
                onClicked: popup.powerRequested()
            }
            LinkText {
                objectName: "btSettings"
                text: "Bluetooth settings…"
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
