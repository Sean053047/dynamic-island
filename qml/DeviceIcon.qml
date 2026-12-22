import QtQuick
import org.kde.kirigami as Kirigami
import "logic.js" as L

// A device as a small icon. AirPods show the sides in use: the left one, the right one or both,
// in the accent color while in an ear, and the case once both are in it.
Item {
    id: icon

    // One of L.deviceList, or null.
    property var device: null
    property color color: palette.windowText
    readonly property var pods: device && device.pods ? device.pods : null
    readonly property var sides: L.podsSides(pods)

    implicitWidth: 18
    implicitHeight: 18

    Kirigami.Icon {
        anchors.fill: parent
        visible: icon.pods === null
        source: icon.device ? L.deviceIcon(icon.device) : ""
        fallback: "preferences-system-bluetooth"
        color: icon.color
        isMask: true
    }
    Row {
        objectName: "iconBuds"
        visible: icon.pods !== null && !icon.sides.stored
        anchors.centerIn: parent
        spacing: icon.height * 0.06
        Earbud {
            objectName: "iconLeft"
            visible: icon.sides.left
            width: height * 44 / 60
            height: icon.height * 0.86
            plain: icon.height < 24
            color: icon.pods && icon.pods.leftAt === "ear" ? palette.accent : icon.color
        }
        Earbud {
            objectName: "iconRight"
            visible: icon.sides.right
            rightSide: true
            width: height * 44 / 60
            height: icon.height * 0.86
            plain: icon.height < 24
            color: icon.pods && icon.pods.rightAt === "ear" ? palette.accent : icon.color
        }
    }
    PodsCase {
        objectName: "iconCase"
        visible: icon.pods !== null && icon.sides.stored
        anchors.centerIn: parent
        width: icon.width
        height: width * 0.8
        color: icon.color
    }
}
