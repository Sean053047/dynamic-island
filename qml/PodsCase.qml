import QtQuick

// The charging case as a small icon: a pebble with the lid's edge and its light.
Item {
    id: box

    property color color: palette.windowText
    property color detail: "#1c1c1e"

    implicitWidth: 20
    implicitHeight: 16

    Rectangle {
        anchors.fill: parent
        radius: height * 0.42
        color: box.color
        Rectangle {
            y: parent.height * 0.34
            width: parent.width
            height: Math.max(1, parent.height * 0.07)
            color: box.detail
        }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.56
            width: Math.max(2, parent.height * 0.14)
            height: width
            radius: width / 2
            color: box.detail
        }
    }
}
