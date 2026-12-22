import QtQuick
import "logic.js" as L

Item {
    id: tab

    property bool hour12: false

    property var timer
    property int setMinutes: 25
    property int setSeconds: 0
    // The time set, in minutes (60 min 30 s is 60.5).
    readonly property real setTotal: setMinutes + setSeconds / 60
    readonly property bool active: timer.running || timer.paused
    readonly property real leftMs: timer.paused ? timer.pausedRemainingMs : timer.remainingMs

    // What the numbers and the tape show while setting: it glides to setTotal, so they count and
    // slide together; dragging the tape follows the pointer straight away instead.
    property real shown: setTotal
    Behavior on shown {
        enabled: !tape.dragging
        NumberAnimation { duration: 420; easing.type: Easing.OutCubic }
    }
    readonly property int shownSeconds: Math.round(shown * 60)
    // While it runs, +1 / +5 min glide in the same way: the time is added at once, and `bump` holds
    // the display back by it, then eases to 0. The countdown keeps going underneath.
    property real bump: 0
    NumberAnimation on bump {
        id: bumpGlide
        running: false
        to: 0
        duration: 420
        easing.type: Easing.OutCubic
    }
    readonly property real leftShownMs: Math.max(0, leftMs + bump)
    function addTime(minutes) {
        bump -= minutes * 60000
        timer.addMinutes(minutes)
        bumpGlide.restart()
    }
    readonly property string clock: active ? L.countdownText(leftShownMs)
        : Math.floor(shownSeconds / 60) + ":" + String(shownSeconds % 60).padStart(2, "0")

    // Typing the time: click the minutes (or the seconds), then digits. Minutes take up to three
    // (Enter or the third moves on to the seconds); seconds up to two, 0-59 (Enter or the second sets
    // it). Backspace takes one back, Esc puts the old time back.
    property string editing: ""          // "", "min" or "sec"
    property string typed: ""
    property var before: null
    readonly property bool typing: editing !== ""

    function beginEdit(field) {
        if (active)
            return
        if (!editing)
            before = { m: setMinutes, s: setSeconds }
        editing = field
        typed = ""
        editor.forceActiveFocus()
    }
    function endEdit() {
        editing = ""
        typed = ""
        before = null
        tab.forceActiveFocus()
    }
    // Done typing, by Start or a click elsewhere: what was typed stays, padded (1 is 1:00, 12 then 1
    // is 12:01); the values are set as each digit is typed.
    function finishEdit() {
        if (editing)
            endEdit()
    }
    function cancelEdit() {
        if (before) {
            setMinutes = before.m
            setSeconds = before.s
        }
        endEdit()
    }
    // A digit, Enter (key "enter") or Backspace ("back") while editing.
    function editKey(key) {
        if (key === "back") {
            typed = typed.slice(0, -1)
        } else if (key === "enter") {
            if (editing === "min") {
                editing = "sec"
                typed = ""
            } else {
                endEdit()
            }
            return
        } else if (typed.length < (editing === "min" ? 3 : 2)) {
            // New minutes start a new time: the seconds go back to :00 until typed.
            if (editing === "min" && typed === "")
                setSeconds = 0
            typed += key
        }
        const n = typed === "" ? 0 : parseInt(typed, 10)
        if (editing === "min") {
            setMinutes = n
            if (typed.length === 3) {
                editing = "sec"
                typed = ""
            }
        } else {
            setSeconds = Math.min(59, n)
            // Two digits, or one that can't begin a valid second (6-9), set the time.
            if (typed.length === 2 || (typed.length === 1 && n > 5))
                endEdit()
        }
    }

    Item {
        id: editor
        objectName: "timerEditor"
        Keys.onPressed: event => {
            if (event.key >= Qt.Key_0 && event.key <= Qt.Key_9)
                tab.editKey(String(event.key - Qt.Key_0))
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                tab.editKey("enter")
            else if (event.key === Qt.Key_Backspace)
                tab.editKey("back")
            else if (event.key === Qt.Key_Escape)
                tab.cancelEdit()
            else
                return
            event.accepted = true
        }
        // Clicking elsewhere keeps what was typed.
        onActiveFocusChanged: if (!activeFocus && tab.editing) {
            tab.editing = ""
            tab.typed = ""
            tab.before = null
        }
    }

    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 14
        spacing: 0

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            readonly property int split: tab.clock.lastIndexOf(":")
            Text {
                id: minutesText
                objectName: "timerMinutes"
                text: tab.editing === "min" ? (tab.typed || "0") : tab.clock.slice(0, parent.split)
                color: tab.editing === "min" ? palette.accent : palette.windowText
                font.pixelSize: 84
                font.weight: Font.ExtraLight
                font.letterSpacing: -2
                font.features: { "tnum": 1 }
                EditMark { visible: tab.editing === "min" }
                MouseArea {
                    anchors.fill: parent
                    enabled: !tab.active
                    cursorShape: enabled ? Qt.IBeamCursor : Qt.ArrowCursor
                    onClicked: tab.beginEdit("min")
                }
            }
            Text {
                objectName: "timerSeconds"
                anchors.baseline: minutesText.baseline
                text: tab.editing === "sec" ? ":" + (tab.typed || "").padStart(2, "_")
                    : tab.clock.slice(parent.split)
                color: tab.editing === "sec" ? palette.accent : palette.placeholderText
                font.pixelSize: 40
                font.weight: Font.Light
                font.features: { "tnum": 1 }
                EditMark { visible: tab.editing === "sec" }
                MouseArea {
                    anchors.fill: parent
                    enabled: !tab.active
                    cursorShape: enabled ? Qt.IBeamCursor : Qt.ArrowCursor
                    onClicked: tab.beginEdit("sec")
                }
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: tab.editing === "min" ? "Type the minutes · Enter for seconds · Esc to cancel"
                : tab.editing === "sec" ? "Type the seconds (0-59) · Enter to set"
                : !tab.active ? "Drag the tape, scroll, or click the time to type it"
                : tab.timer.paused ? "Paused"
                : "Ends at " + L.clockTime(new Date(tab.timer.endMs), tab.hour12)
            color: palette.placeholderText
            font.pixelSize: 12
        }

        Item { width: 1; height: 22 }

        Tape {
            id: tape
            objectName: "tape"
            anchors.horizontalCenter: parent.horizontalCenter
            width: 640
            height: 56
            minutes: tab.active ? tab.leftShownMs / 60000 : tab.shown
            value: tab.setTotal
            maxMinutes: 999
            interactive: !tab.active
            onPicked: m => {
                const s = Math.round(m * 60)
                tab.setMinutes = Math.floor(s / 60)
                tab.setSeconds = s % 60
            }
        }

        Item { width: 1; height: 18 }

        Row {
            visible: !tab.active
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 6
            Repeater {
                model: [1, 3, 5, 10, 15, 25, 45, 60]
                delegate: Pill {
                    required property int modelData
                    required property int index
                    objectName: "preset-" + modelData
                    height: 30
                    text: index === 7 ? modelData + " min" : String(modelData)
                    selected: tab.setMinutes === modelData && tab.setSeconds === 0
                    onClicked: {
                        tab.setMinutes = modelData
                        tab.setSeconds = 0
                    }
                }
            }
            Item { width: 4; height: 1 }
            Pill {
                objectName: "timerStart"
                // The same height as the presets beside it, so the row lines up.
                height: 30
                text: "Start"
                primary: true
                enabled: tab.setTotal > 0
                opacity: enabled ? 1 : 0.4
                onClicked: {
                    tab.finishEdit()
                    tab.timer.start(tab.setTotal)
                }
            }
            Pill {
                objectName: "pomodoroStart"
                height: 30
                text: "Pomodoro"
                toolTip: "25 minutes of focus, then a 5 minute break; every fourth break is 15 minutes"
                onClicked: {
                    tab.finishEdit()
                    tab.timer.startPomodoro()
                }
            }
        }

        Text {
            objectName: "pomodoroPhase"
            visible: tab.active && tab.timer.pomodoro === true
            anchors.horizontalCenter: parent.horizontalCenter
            bottomPadding: 10
            text: !tab.timer.pomodoro ? "" : (tab.timer.phase === "work" ? "Focus" : tab.timer.phase === "longBreak" ? "Long break" : "Break") + " · round " + tab.timer.round
            color: tab.timer.phase === "work" ? "#ff6b5a" : "#30d158"
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }

        Row {
            visible: tab.active
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 10
            Pill {
                objectName: "timerReset"
                iconName: "edit-undo"
                toolTip: "Reset"
                onClicked: tab.timer.reset()
            }
            Pill {
                objectName: "timerToggle"
                primary: true
                iconName: tab.timer.running ? "media-playback-pause" : "media-playback-start"
                text: tab.timer.running ? "Pause" : "Resume"
                onClicked: tab.timer.running ? tab.timer.pause() : tab.timer.resume()
            }
            Pill {
                objectName: "timerAdd1"
                text: "+1 min"
                onClicked: tab.addTime(1)
            }
            Pill {
                objectName: "timerAdd5"
                text: "+5 min"
                onClicked: tab.addTime(5)
            }
            Pill {
                objectName: "pomodoroSkip"
                visible: tab.timer.pomodoro === true
                text: "Skip"
                toolTip: "End this phase and start the next"
                onClicked: tab.timer.skipPhase()
            }
        }
    }

    // An underline under the field being typed in.
    component EditMark: Rectangle {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: -2
        width: parent.width
        height: 2
        radius: 1
        color: palette.accent
    }
}
