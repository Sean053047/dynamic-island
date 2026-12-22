import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami

// Power off, restart, sleep, log out and lock, from the power button (right-click).
PanelMenu {
    id: popup

    signal chosen(string key)

    readonly property var items: [
        { key: "shutdown", label: "Power off", icon: "system-shutdown" },
        { key: "reboot", label: "Restart", icon: "system-reboot" },
        { key: "sleep", label: "Sleep", icon: "system-suspend" },
        { key: "logout", label: "Log out", icon: "system-log-out" },
        { key: "lock", label: "Lock", icon: "system-lock-screen" }
    ]

    padding: 6
    width: 180

    contentItem: Column {
        Repeater {
            model: popup.items
            delegate: Rectangle {
                required property var modelData
                objectName: "power-" + modelData.key
                width: popup.availableWidth
                height: 34
                radius: 8
                color: area.containsMouse ? palette.button : "transparent"
                Kirigami.Icon {
                    id: icon
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16
                    height: 16
                    source: modelData.icon
                    color: modelData.key === "shutdown" && area.containsMouse ? "#ff6b6b" : palette.windowText
                    isMask: true
                }
                Text {
                    anchors.left: icon.right
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.label
                    color: palette.windowText
                    font.pixelSize: 13
                }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        popup.close()
                        popup.chosen(modelData.key)
                    }
                }
            }
        }
    }
}
