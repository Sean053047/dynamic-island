import QtQuick
import org.kde.kirigami as Kirigami
import "logic.js" as L

// The latest notifications on Home, under the clock: as many rows as fit in room, newest first.
// Nothing shows when there are none. A click opens the app, as on the Notifications tab.
Column {
    id: list

    // NotificationHistory.items: newest first, {id, app, icon, title, body, time, desktopEntry, origin}.
    property var items: []
    property real lastSeen: 0
    property var now: () => Date.now()
    // The height there is to fill.
    property real room: 0
    readonly property int rowHeight: 44
    readonly property int headerHeight: header.implicitHeight + spacing
    readonly property int fits: Math.max(0, Math.floor((room - headerHeight) / rowHeight))
    readonly property var shown: items.slice(0, fits)
    signal openRequested(string id, string desktopEntry, string origin)

    visible: shown.length > 0
    spacing: 4

    Text {
        id: header
        text: "NOTIFICATIONS"
        color: palette.placeholderText
        font.pixelSize: 11
        font.weight: Font.DemiBold
        font.letterSpacing: 0.6
    }
    Repeater {
        model: list.shown
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property bool isNew: L.isNewItem(modelData, list.lastSeen)
            objectName: "homeNotif" + index
            width: list.width
            height: list.rowHeight - 4
            radius: 10
            color: area.containsMouse ? palette.alternateBase : "transparent"

            Kirigami.Icon {
                id: appIcon
                x: 6
                anchors.verticalCenter: parent.verticalCenter
                width: 18
                height: 18
                source: row.modelData.icon || "preferences-desktop-notification"
                fallback: "preferences-desktop-notification"
            }
            Text {
                id: title
                anchors.left: appIcon.right
                anchors.leftMargin: 8
                anchors.right: ago.left
                anchors.rightMargin: 6
                y: 4
                text: row.modelData.title || row.modelData.app
                color: row.isNew ? palette.windowText : palette.text
                font.pixelSize: 12
                font.weight: row.isNew ? Font.DemiBold : Font.Normal
                elide: Text.ElideRight
            }
            Text {
                id: ago
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.baseline: title.baseline
                text: L.ago(row.modelData.time, list.now())
                color: palette.mid
                font.pixelSize: 10
                font.features: { "tnum": 1 }
            }
            Text {
                anchors.left: title.left
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.top: title.bottom
                anchors.topMargin: 2
                text: row.modelData.body || row.modelData.app
                color: palette.placeholderText
                font.pixelSize: 11
                elide: Text.ElideRight
                maximumLineCount: 1
            }
            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: list.openRequested(row.modelData.id, row.modelData.desktopEntry || "", row.modelData.origin || "")
            }
        }
    }
}
