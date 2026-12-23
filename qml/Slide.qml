import QtQuick

// Content of one of the island's states: fades and slides in when shown, out when not.
Item {
    id: slide
    property bool shown
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    // On its way out it stays where it was, not in the middle of an island growing into the panel.
    property real shownHeight: 0
    // Out of an island folded to nothing, none of it shows.
    clip: !shown
    height: shown ? parent.height : Math.min(parent.height, shownHeight)
    onHeightChanged: if (shown) shownHeight = height
    opacity: shown ? 1 : 0
    visible: opacity > 0
    // Old content leaves fast and the new one fades in after it, so they never overlap visibly.
    Behavior on opacity {
        SequentialAnimation {
            PauseAnimation { duration: slide.shown ? 90 : 0 }
            NumberAnimation { duration: slide.shown ? 180 : 90 }
        }
    }
    transform: Translate {
        x: slide.shown ? 0 : 12
        Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
    }
}
