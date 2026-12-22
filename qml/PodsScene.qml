import QtQuick
import "logic.js" as L

// AirPods and their case as one picture. The buds float while they're in use, with two arcs beside
// the ones in an ear, and slide into the case when they're put back. Everything moves only when
// something changes.
Item {
    id: scene

    property var pods: null
    readonly property string leftAt: L.podPlace(pods, "left")
    readonly property string rightAt: L.podPlace(pods, "right")
    // The case comes in once a side is in it, or neither can be reached.
    readonly property bool caseShown: leftAt === "case" || rightAt === "case" || (leftAt === "gone" && rightAt === "gone")
    readonly property bool lidOpen: caseShown && L.podsLidOpen(pods)
    readonly property color body: "#f5f5f7"
    readonly property color edge: Qt.rgba(0, 0, 0, 0.14)
    // The arcs draw themselves once when the picture appears.
    property bool ready: false
    Component.onCompleted: ready = true

    implicitWidth: 260
    implicitHeight: 150

    Item {
        width: 260
        height: 150
        anchors.centerIn: parent
        // One beside the case: the two together sit in the middle.
        anchors.horizontalCenterOffset: scale * (scene.leftAt === scene.rightAt || !scene.caseShown || scene.leftAt === "gone" || scene.rightAt === "gone" ? 0 : scene.rightAt === "case" ? 26 : -26)
        Behavior on anchors.horizontalCenterOffset { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        scale: Math.min(scene.width / width, scene.height / height)

        Item {
            id: pebble
            objectName: "sceneCase"
            readonly property bool shown: scene.caseShown
            property real lid: scene.lidOpen ? 1 : 0
            Behavior on lid { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
            x: 76
            y: shown ? 0 : 30
            opacity: shown ? 1 : 0
            Behavior on y { NumberAnimation { duration: 360; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 240 } }
            // The lid from the inside, behind the buds.
            Rectangle {
                y: 80 - height
                opacity: Math.min(1, 4 * pebble.lid)
                width: 108
                height: 26 + 26 * pebble.lid
                radius: 26
                bottomLeftRadius: 6
                bottomRightRadius: 6
                color: Qt.darker(scene.body, 1.1)
                border.color: scene.edge
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 7
                    radius: 19
                    color: Qt.darker(scene.body, 1.28)
                }
            }
        }

        SceneBud { objectName: "sceneLeft"; at: scene.leftAt }
        SceneBud { objectName: "sceneRight"; at: scene.rightAt; rightSide: true }

        // The front of the case, over the buds in it.
        Item {
            x: pebble.x
            y: pebble.y
            z: 2
            opacity: pebble.opacity
            Rectangle {
                y: 54
                width: 108
                height: 52
                topLeftRadius: 26
                topRightRadius: 26
                color: scene.body
                border.color: scene.edge
                opacity: 1 - pebble.lid
            }
            Rectangle {
                y: 80
                width: 108
                height: 62
                topLeftRadius: 5
                topRightRadius: 5
                bottomLeftRadius: 34
                bottomRightRadius: 34
                color: scene.body
                border.color: scene.edge
                // Where the lid meets it.
                Rectangle {
                    width: parent.width
                    height: 1.5
                    color: Qt.darker(scene.body, 1.6)
                }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 18
                    width: 6
                    height: 6
                    radius: 3
                    color: scene.pods && scene.pods.box.live ? palette.accent : Qt.darker(scene.body, 1.35)
                }
            }
        }
    }

    component SceneBud: Earbud {
        id: bud
        property string at: "gone"
        readonly property bool stored: at === "case" || (at === "gone" && scene.leftAt === scene.rightAt)
        readonly property bool inEar: at === "ear" && scene.ready
        // How far its middle is from the picture's, to its own side.
        readonly property real away: stored ? 25 : scene.caseShown ? 90 : 38
        width: 44
        height: 60
        x: 130 + (rightSide ? away : -away) - width / 2
        y: stored ? (scene.lidOpen ? 48 : 80) : (scene.caseShown ? 38 : 45) + (at === "out" ? 12 : 0)
        z: stored ? 1 : 3
        scale: stored ? 0.95 : scene.caseShown ? 1.15 : 1.5
        rotation: at === "out" ? (rightSide ? 14 : -14) : 0
        opacity: stored ? pebble.opacity : at === "gone" ? 0.25 : 1
        color: scene.body
        edge: scene.edge
        innerArc: inEar ? 1 : 0
        outerArc: inEar ? 1 : 0
        Behavior on x { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        Behavior on y { NumberAnimation { duration: 300; easing.type: Easing.OutBack; easing.overshoot: 1.1 } }
        Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        Behavior on rotation { NumberAnimation { duration: 300; easing.type: Easing.OutBack } }
        Behavior on opacity { NumberAnimation { duration: 240 } }
        Behavior on innerArc { NumberAnimation { duration: 260 } }
        Behavior on outerArc { SequentialAnimation { PauseAnimation { duration: 180 } NumberAnimation { duration: 320 } } }
    }
}
