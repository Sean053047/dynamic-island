import QtQuick
import org.kde.kirigami as Kirigami

// The connected devices, from the device battery button (right-click): the one picked is what the
// button shows from then on.
PanelMenu {
    id: popup

    // From L.deviceList.
    property var devices: []
    // The one the button shows, by id.
    property string shownId: ""
    signal picked(string id)
    signal detailsRequested()

    padding: 8
    width: 270

    contentItem: Column {
        spacing: 2
        Text {
            leftPadding: 6
            bottomPadding: 4
            text: "SHOW ON THE BUTTON"
            color: palette.placeholderText
            font.pixelSize: 11
            font.weight: Font.DemiBold
            font.letterSpacing: 0.6
        }
        Repeater {
            model: popup.devices
            delegate: Rectangle {
                id: row
                required property var modelData
                required property int index
                readonly property bool current: popup.shownId === modelData.id
                objectName: "deviceRow" + index
                width: popup.availableWidth
                height: 36
                radius: 8
                color: area.containsMouse ? palette.button : "transparent"
                DeviceIcon {
                    id: icon
                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    device: row.modelData
                    color: palette.windowText
                }
                Text {
                    anchors.left: icon.right
                    anchors.leftMargin: 10
                    anchors.right: level.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.name
                    color: palette.windowText
                    font.pixelSize: 13
                    font.weight: row.current ? Font.DemiBold : Font.Normal
                    elide: Text.ElideRight
                }
                Text {
                    id: level
                    anchors.right: tick.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.battery >= 0 ? row.modelData.battery + "%" : "–"
                    color: row.modelData.battery >= 0 && row.modelData.battery <= 15 ? "#ff6b6b" : palette.placeholderText
                    font.pixelSize: 12
                    font.features: { "tnum": 1 }
                }
                Kirigami.Icon {
                    id: tick
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 12
                    height: 12
                    opacity: row.current ? 1 : 0
                    source: "checkmark-symbolic"
                    color: palette.accent
                    isMask: true
                }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: popup.picked(row.modelData.id)
                }
            }
        }
        Text {
            objectName: "deviceDetails"
            leftPadding: 6
            topPadding: 6
            bottomPadding: 4
            text: "Details…"
            color: palette.accent
            font.pixelSize: 12
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: popup.detailsRequested()
            }
        }
    }
}
