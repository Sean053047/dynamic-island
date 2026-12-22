import QtQuick
import QtQuick.Controls as QQC
import "logic.js" as L

// Lyrics in a dark rounded box: the line being sung in bright white in the middle, the ones around it
// in grey, as many as fit. The page scrolls along with the song. Clicking a line, or Enter on it with
// the keyboard cursor, jumps the song there. Lyrics without times just scroll by hand.
Item {
    id: view

    // From LyricsSource.
    property string state: "idle"
    property var lines: []
    property string plain: ""
    property real positionMs: 0
    property bool playing: false
    signal seekRequested(real ms)
    // How much of the box is open, from its left edge. The text keeps its full width behind it, so its
    // lines don't wrap differently on the way.
    property real openWidth: width

    readonly property bool synced: state === "synced"
    // The box is dark in either theme, so its text doesn't follow the theme's colours.
    readonly property color sungColor: "#ffffff"
    readonly property color restColor: Qt.rgba(1, 1, 1, 0.42)
    // A line lights this much before it's sung, so it's there to be read in time.
    readonly property int leadMs: 150

    // The line being sung, or -1 before the first. It changes only when the next one is due, so
    // nothing is redrawn in between.
    property int current: -1
    property real baseMs: 0
    property real baseAt: 0
    onPositionMsChanged: {
        baseMs = positionMs
        baseAt = Date.now()
        update()
    }
    onPlayingChanged: {
        baseMs = positionMs
        baseAt = Date.now()
        update()
    }
    function update() {
        turn.stop()
        // Out of sight it stands still: moving would redraw the whole panel for nothing.
        if (!visible || !synced)
            return
        const at = baseMs + (playing ? Date.now() - baseAt : 0) + leadMs
        const line = L.lyricLine(lines, at)
        // The player's own reports can be a little behind the count; that isn't a step back.
        if (line !== current - 1 || at < lines[current].ms - 400)
            current = line
        const next = lines[current + 1]
        if (playing && next) {
            turn.interval = Math.max(20, Math.min(60000, next.ms - at))
            turn.start()
        }
    }
    Timer {
        id: turn
        onTriggered: view.update()
    }

    // The lines are made the first time they show; most times the panel opens, they never do.
    property bool seen: false
    Component.onCompleted: if (visible) seen = true
    onVisibleChanged: {
        if (!visible) {
            turn.stop()
            glide.stop()
            return
        }
        seen = true
        baseMs = positionMs
        baseAt = Date.now()
        update()
        Qt.callLater(view.follow, false)
    }
    onLinesChanged: {
        current = -1
        reading.stop()
        update()
        Qt.callLater(view.follow, false)
    }
    onSyncedChanged: update()
    onCurrentChanged: follow(true)
    onHeightChanged: if (view.visible) Qt.callLater(view.follow, false)

    // Reading by hand (the wheel, a drag or the arrow keys) stops the page following for a while.
    Timer {
        id: reading
        interval: 4000
        onTriggered: view.follow(true)
    }
    function hold() {
        glide.stop()
        reading.restart()
    }

    // Puts the sung line in the middle of the box.
    function follow(smoothly) {
        const row = rows.itemAt(Math.max(0, current))
        if (!row || !visible || reading.running)
            return
        const to = Math.max(0, Math.min(list.contentHeight - list.height, row.y + column.y + row.height / 2 - list.height / 2))
        glide.stop()
        if (smoothly && Math.abs(to - list.contentY) < list.height * 1.5) {
            glide.to = to
            glide.start()
        } else {
            list.contentY = to
        }
    }
    NumberAnimation {
        id: glide
        target: list
        property: "contentY"
        duration: 450
        easing.type: Easing.InOutQuad
    }

    Rectangle {
        objectName: "lyricsBox"
        width: view.openWidth
        height: view.height
        radius: 18
        color: Qt.rgba(0.05, 0.05, 0.06, 0.72)
        border.color: Qt.rgba(1, 1, 1, 0.08)
    }

    Item {
        width: view.openWidth
        height: view.height
        clip: view.openWidth < view.width
        Item {
            width: view.width
            height: view.height

            Flickable {
                id: list
                objectName: "lyricsList"
                visible: view.synced
                anchors.fill: parent
                anchors.margins: 14
                clip: true
                contentWidth: width
                contentHeight: column.height + 2 * column.y
                boundsBehavior: Flickable.StopAtBounds
                onMovementStarted: view.hold()
                onMovementEnded: view.hold()

                Column {
                    id: column
                    // Room above the first line and below the last, so they too can be in the middle.
                    y: Math.max(0, list.height / 2 - 18)
                    width: list.width
                    // New lines get their places a frame later; only then is there a line to go to.
                    onHeightChanged: if (view.visible) Qt.callLater(view.follow, false)

                    Repeater {
                        id: rows
                        model: view.synced && view.seen ? view.lines : []

                        delegate: Rectangle {
                            id: row
                            required property var modelData
                            required property int index
                            readonly property bool sung: index === view.current
                            objectName: "lyricLine" + index
                            width: column.width
                            height: words.height + 14
                            radius: 10
                            color: lineArea.containsMouse || keyInside ? Qt.rgba(1, 1, 1, 0.08) : "transparent"
                            // The panel's keyboard cursor is on this line.
                            property bool keyInside: false
                            onKeyInsideChanged: if (keyInside) view.hold()

                            Text {
                                id: words
                                objectName: "lyricText" + row.index
                                anchors.verticalCenter: parent.verticalCenter
                                x: 16
                                width: parent.width - 32
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap
                                text: String(row.modelData.text || "").trim() || "♪"
                                color: row.sung ? view.sungColor : lineArea.containsMouse || row.keyInside ? Qt.rgba(1, 1, 1, 0.7) : view.restColor
                                Behavior on color { ColorAnimation { duration: 220 } }
                                font.pixelSize: 16
                                // The same weight for all: a bolder one would wrap differently and move the page.
                                font.weight: Font.DemiBold
                                scale: row.sung ? 1.06 : 1
                                Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                            }
                            MouseArea {
                                id: lineArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    // Its place in the middle right away, wherever the reading had got to.
                                    reading.stop()
                                    view.seekRequested(row.modelData.ms)
                                    view.follow(true)
                                }
                            }
                        }
                    }
                }
            }

            QQC.ScrollView {
                visible: view.state === "plain"
                anchors.fill: parent
                anchors.margins: 18
                Text {
                    objectName: "lyricsPlain"
                    width: view.width - 48
                    text: view.plain
                    color: Qt.rgba(1, 1, 1, 0.75)
                    font.pixelSize: 14
                    lineHeight: 1.35
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                }
            }
        }
    }
}
