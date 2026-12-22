import QtQuick
import QtTest
import "../qml"

Item {
    id: stage
    width: 860
    height: 360

    property real t: 0

    Component {
        id: comp
        Item {
            width: 860
            height: 360
            property alias tab: tab
            property alias model: model
            TimerModel { id: model; now: () => stage.t }
            TimerTab { id: tab; anchors.fill: parent; timer: model }
        }
    }

    TestCase {
        name: "TimerTab"
        when: windowShown

        function make() {
            stage.t = 0
            return createTemporaryObject(comp, stage)
        }

        function test_pomodoro_button_and_skip() {
            const h = make()
            mouseClick(findChild(h.tab, "pomodoroStart"))
            compare(h.model.pomodoro, true)
            compare(h.model.phase, "work")
            const label = findChild(h.tab, "pomodoroPhase")
            verify(label.visible)
            compare(label.text, "Focus · round 1")
            // Clicks closer together than the double-click time merge into one in tests.
            wait(Qt.styleHints.mouseDoubleClickInterval + 50)
            mouseClick(findChild(h.tab, "pomodoroSkip"))
            compare(h.model.phase, "break")
            compare(label.text, "Break · round 1")
            wait(Qt.styleHints.mouseDoubleClickInterval + 50)
            mouseClick(findChild(h.tab, "timerReset"))
            compare(h.model.pomodoro, false)
            compare(label.visible, false)
        }

        function typeKeys(keys) {
            for (const k of keys)
                keyClick(k === "enter" ? Qt.Key_Return : k === "esc" ? Qt.Key_Escape : k === "back" ? Qt.Key_Backspace : k)
        }

        function test_type_minutes_enter_then_seconds() {
            const h = make()
            mouseClick(findChild(h.tab, "timerMinutes"))
            compare(h.tab.editing, "min")
            typeKeys(["6", "0", "enter"])
            compare(h.tab.editing, "sec")
            compare(h.tab.setMinutes, 60)
            typeKeys(["3", "0"])
            compare(h.tab.editing, "")
            compare(h.tab.setMinutes, 60)
            compare(h.tab.setSeconds, 30)
        }

        function test_three_digits_move_on_and_one_digit_enter_sets() {
            const h = make()
            mouseClick(findChild(h.tab, "timerMinutes"))
            typeKeys(["0", "6", "0"])
            compare(h.tab.editing, "sec")
            compare(h.tab.setMinutes, 60)
            typeKeys(["4", "enter"])
            compare(h.tab.editing, "")
            compare(h.tab.setSeconds, 4)
        }

        function test_seconds_stay_below_sixty() {
            const h = make()
            mouseClick(findChild(h.tab, "timerSeconds"))
            compare(h.tab.editing, "sec")
            // 6-9 can't start a valid second: it is the second, and the time is set.
            typeKeys(["7"])
            compare(h.tab.setSeconds, 7)
            compare(h.tab.editing, "")
            mouseClick(findChild(h.tab, "timerSeconds"))
            typeKeys(["5", "9"])
            compare(h.tab.setSeconds, 59)
        }

        function test_backspace_and_escape() {
            const h = make()
            h.tab.setMinutes = 25
            mouseClick(findChild(h.tab, "timerMinutes"))
            typeKeys(["1", "2", "back"])
            compare(h.tab.setMinutes, 1)
            typeKeys(["esc"])
            compare(h.tab.editing, "")
            compare(h.tab.setMinutes, 25)
            compare(h.tab.setSeconds, 0)
        }

        function test_start_counts_the_seconds() {
            const h = make()
            mouseClick(findChild(h.tab, "timerMinutes"))
            typeKeys(["1", "enter", "3", "0"])
            mouseClick(findChild(h.tab, "timerStart"))
            verify(h.model.running)
            compare(h.model.remainingMs, 90000)
        }

        function test_numbers_and_tape_glide_together() {
            const h = make()
            h.tab.setMinutes = 5
            tryCompare(h.tab, "shown", 5)
            mouseClick(findChild(h.tab, "preset-60"))
            // On its way, not there at once; the tape follows the same value.
            verify(h.tab.shown < 60)
            compare(findChild(h.tab, "tape").minutes, h.tab.shown)
            tryCompare(h.tab, "shown", 60)
        }

        function test_drag_sets_seconds() {
            const h = make()
            h.tab.setMinutes = 10
            const tape = findChild(h.tab, "tape")
            // 64 px a minute: 96 px is a minute and a half.
            mouseDrag(tape, tape.width / 2, 20, -96, 0)
            compare(h.tab.setMinutes, 11)
            compare(h.tab.setSeconds, 30)
            // Far to the left stops at 0:00, where Start waits for some time.
            mouseDrag(tape, tape.width / 2, 20, 2000, 0)
            compare(h.tab.setMinutes, 0)
            compare(h.tab.setSeconds, 0)
            verify(!findChild(h.tab, "timerStart").enabled)
        }

        function test_start_while_typing_pads_with_zeros() {
            // 1, Enter, Start: 1:00, even though the seconds were 45 before.
            let h = make()
            h.tab.setSeconds = 45
            mouseClick(findChild(h.tab, "timerMinutes"))
            typeKeys(["1", "enter"])
            mouseClick(findChild(h.tab, "timerStart"))
            compare(h.tab.editing, "")
            compare(h.model.remainingMs, 60000)
            // 12, Enter, 1, Start: 12:01.
            h = make()
            mouseClick(findChild(h.tab, "timerMinutes"))
            typeKeys(["1", "2", "enter", "1"])
            mouseClick(findChild(h.tab, "timerStart"))
            compare(h.tab.editing, "")
            compare(h.model.remainingMs, (12 * 60 + 1) * 1000)
            // Minutes only, then Start straight away: 5:00.
            h = make()
            mouseClick(findChild(h.tab, "timerMinutes"))
            typeKeys(["5"])
            mouseClick(findChild(h.tab, "timerStart"))
            compare(h.model.remainingMs, 5 * 60000)
        }

        function test_added_minutes_glide_in() {
            const h = make()
            mouseClick(findChild(h.tab, "preset-5"))
            mouseClick(findChild(h.tab, "timerStart"))
            // The running controls replace the presets on the next layout pass.
            waitForItemPolished(findChild(h.tab, "timerAdd5").parent)
            mouseClick(findChild(h.tab, "timerAdd5"))
            // The timer has the time at once; the numbers and the tape get there smoothly.
            compare(h.model.remainingMs, 10 * 60000)
            verify(h.tab.leftShownMs < 10 * 60000)
            compare(findChild(h.tab, "tape").minutes, h.tab.leftShownMs / 60000)
            tryCompare(h.tab, "leftShownMs", 10 * 60000)
            mouseClick(findChild(h.tab, "timerAdd1"))
            tryCompare(h.tab, "leftShownMs", 11 * 60000)
        }

        function test_start_lines_up_with_the_presets() {
            const h = make()
            const row = ["preset-1", "preset-60", "timerStart", "pomodoroStart"].map(n => findChild(h.tab, n))
            for (const p of row) {
                compare(p.y, row[0].y, p.objectName)
                compare(p.height, row[0].height, p.objectName)
            }
        }

        function test_preset_sets_without_starting() {
            const h = make()
            mouseClick(findChild(h.tab, "preset-10"))
            compare(h.tab.setMinutes, 10)
            compare(h.model.running, false)
        }

        function test_scroll_on_tape_changes_minutes() {
            const h = make()
            const tape = findChild(h.tab, "tape")
            const before = h.tab.setMinutes
            mouseWheel(tape, tape.width / 2, 20, 0, 120)
            compare(h.tab.setMinutes, before + 1)
            mouseWheel(tape, tape.width / 2, 20, 0, -240)
            compare(h.tab.setMinutes, before - 1)
        }

        function test_drag_tape_changes_minutes() {
            const h = make()
            const tape = findChild(h.tab, "tape")
            const before = h.tab.setMinutes
            mouseDrag(tape, tape.width / 2, 20, -128, 0)
            compare(h.tab.setMinutes, before + 2)
        }

        function test_minutes_stay_in_range() {
            const h = make()
            h.tab.setMinutes = 1
            const tape = findChild(h.tab, "tape")
            mouseWheel(tape, tape.width / 2, 20, 0, -120)
            compare(h.tab.setMinutes, 1)
        }

        function test_start_and_controls() {
            const h = make()
            mouseClick(findChild(h.tab, "preset-5"))
            mouseClick(findChild(h.tab, "timerStart"))
            compare(h.model.running, true)
            compare(h.model.remainingMs, 300000)
            // The running controls replace the presets on the next layout pass.
            waitForItemPolished(findChild(h.tab, "timerAdd1").parent)
            mouseClick(findChild(h.tab, "timerAdd1"))
            compare(h.model.remainingMs, 360000)
            mouseClick(findChild(h.tab, "timerToggle"))
            compare(h.model.paused, true)
            mouseClick(findChild(h.tab, "timerReset"))
            compare(h.model.running || h.model.paused, false)
        }
    }
}
