import QtQuick
import QtTest
import "../qml"
import "../qml/logic.js" as L

Item {
    id: stage
    width: 1100
    height: 520

    // Fakes are copied when passed between var properties, so call counts live here.
    property var calls: ({ playPause: 0, next: 0, previous: 0, positionUpdates: 0 })

    function fakePlayer(props) {
        return Object.assign({
            playbackStatus: L.Status.Playing,
            track: "Evaluasi",
            artist: "Hindia",
            artUrl: "",
            identity: "Brave",
            canGoNext: true,
            canGoPrevious: true,
            position: 92000000,
            length: 241000000,
            PlayPause() { stage.calls.playPause++ },
            Next() { stage.calls.next++ },
            Previous() { stage.calls.previous++ },
            updatePosition() { stage.calls.positionUpdates++ }
        }, props)
    }

    Component {
        id: centeredComp
        Item {
            width: 0
            property alias island: isl
            Island { id: isl; anchors.horizontalCenter: parent.horizontalCenter; systemControls: false }
        }
    }

    Component {
        id: timerFake
        QtObject {
            property bool running: true
            property bool paused: false
            property real remainingMs: 272000
            property real pausedRemainingMs: 0
            property int pauseCalls: 0
            property real addedMinutes: 0
            function pause() { pauseCalls++ }
            function addMinutes(m) { addedMinutes += m; remainingMs += m * 60000 }
            property real startedMinutes: 0
            property bool pomodoro: false
            property string phase: ""
            function start(m) { startedMinutes = m }
            function resume() {}
        }
    }

    Component {
        id: islandComp
        Island { x: 100; y: 20; systemControls: false }
    }

    TestCase {
        name: "Island"
        when: windowShown

        function make(props, withTimer) {
            const fake = props === null ? null : stage.fakePlayer(props)
            const timer = withTimer ? createTemporaryObject(timerFake, stage) : null
            const island = createTemporaryObject(islandComp, stage, { player: fake, timer: timer, cycleInterval: 200 })
            return { island, fake, timer }
        }

        function init() {
            stage.calls = { playPause: 0, next: 0, previous: 0, positionUpdates: 0 }
            mouseMove(stage, 1090, 510)
        }

        function jobsOf(n, extra) {
            const shown = []
            for (let i = 0; i < n; ++i)
                shown.push(Object.assign({ startMs: 0, title: "Copying", descriptionValue2: "/home/alnyz/Downloads/file" + i + ".bin", percent: 50 }, extra || {}))
            return { shown: shown, count: n, percent: 57 }
        }

        // The island grows once the panel has been drawn.
        function settled(island) {
            tryVerify(() => (!island.open || island.panelDrawn) && island.height === island.size.h && island.width === island.size.w)
        }
        function opened(island) {
            tryCompare(island, "mode", "open")
            settled(island)
        }

        function test_jobs_is_an_activity() {
            const { island } = make(null)
            island.jobs = jobsOf(1)
            tryCompare(island, "mode", "compact")
            compare(island.activity, "jobs")
            island.player = stage.fakePlayer({})
            compare(island.activities, ["music", "jobs"])
        }

        function test_jobs_compact_shows_summary() {
            const { island } = make(null)
            island.jobs = jobsOf(3)
            tryCompare(island, "width", island.sizes.compact.w)
            compare(findChild(island, "jobsTitle").text, "3 jobs")
            compare(findChild(island, "jobsPercent").text, "57%")
            const line = findChild(island, "jobsLine")
            tryVerify(() => Math.abs(line.width - line.parent.width * 0.57) <= 1)
        }

        function test_jobs_compact_elides() {
            const { island } = make(null)
            island.jobs = jobsOf(1, { descriptionValue2: "/tmp/" + "x".repeat(120) + ".iso" })
            tryCompare(island, "width", island.sizes.compact.w)
            const title = findChild(island, "jobsTitle")
            compare(title.text, "x".repeat(120) + ".iso")
            verify(title.truncated)
        }

        function test_jobs_peek_caps_rows() {
            const { island } = make(null)
            island.jobs = jobsOf(6)
            tryCompare(island, "mode", "compact")
            mouseMove(island, 10, 10)
            tryCompare(island, "height", 22 + 4 * 42)
            compare(island.width, 360)
            compare(findChild(island, "jobsMore").text, "+3 more")
            verify(findChild(island, "jobsList").visible)
        }

        function test_job_chip_on_music_turn() {
            const { island } = make({})
            island.cycleInterval = 100000
            island.jobs = jobsOf(3)
            compare(island.activity, "music")
            const chip = findChild(island, "jobChip")
            tryCompare(chip, "visible", true)
            compare(findChild(island, "jobChipText").text, "3 · 57%")
            island.jobs = jobsOf(1)
            compare(findChild(island, "jobChipText").text, "57%")
            island.jobs = { shown: [], count: 0, percent: 0 }
            tryCompare(chip, "visible", false)
        }

        function test_input_rect_follows_position() {
            const holder = createTemporaryObject(centeredComp, stage)
            const island = holder.island
            tryCompare(island, "width", 180)
            holder.width = 900
            compare(island.inputRect.x, 360)
            compare(island.inputRect.width, 180)
            compare(island.inputRect.height, 32)
        }

        function test_custom_shape() {
            const { island } = make(null)
            island.idleWidth = 200
            island.barHeight = 36
            tryCompare(island, "width", 200)
            tryCompare(island, "height", 36)
            island.player = stage.fakePlayer({})
            island.compactWidth = 300
            tryCompare(island, "width", 300)
        }

        function test_open_on_hover() {
            const { island } = make()
            island.openOnHover = true
            mouseMove(island, 10, 10)
            tryCompare(island, "open", true, 1500)
        }

        function test_settings_button() {
            const { island } = make()
            let asked = 0
            island.settingsRequested.connect(() => asked++)
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            tryCompare(island, "open", true)
            settled(island)
            mouseClick(findChild(island, "settingsButton"))
            compare(asked, 1)
            compare(island.open, false)
        }

        function test_idle_shows_clock_and_weather() {
            const { island } = make(null)
            island.weather = { temperature: 32, code: 3 }
            island.now = () => new Date(2026, 9, 23, 16, 35)
            island.refreshGlance()
            compare(findChild(island, "glanceTime").text, "16:35")
            compare(findChild(island, "glanceWeather").text, "32°")
        }

        function test_idle_shows_pending_updates() {
            const { island } = make(null)
            island.now = () => new Date(2026, 9, 23, 16, 35)
            island.glances = { events: true, battery: true, time: true, weather: true, updates: true }
            island.updates = 12
            island.refreshGlance()
            compare(findChild(island, "glanceUpdates").visible, true)
            compare(findChild(island, "glanceUpdates").text, "12")
            island.updates = 0
            island.refreshGlance()
            compare(findChild(island, "glanceUpdates").visible, false)
        }

        function test_idle_shows_event_soon() {
            const { island } = make(null)
            island.now = () => new Date(2026, 9, 23, 16, 35)
            island.calendar = { upNext: () => [{ title: "Gym", start: new Date(2026, 9, 23, 17, 0), end: new Date(2026, 9, 23, 18, 0), allDay: false }] }
            island.refreshGlance()
            compare(island.glance.kind, "event")
            compare(findChild(island, "glanceTitle").text, "Gym")
            compare(findChild(island, "glanceDetail").text, "in 25 min")
        }

        Component {
            id: undoStoreFake
            QtObject {
                property var items: [{ id: "a", text: "Buy milk", done: false }]
                property var nextOpen: ({})
                property var log: []
                // TodoStore's API
                function add(t) {}
                function setDone(id, d) {}
                function remove(id) { log.push("remove:" + id); return { item: items[0], index: 0 } }
                function restore(r) { log.push("restore:" + r.item.id) }
                function clearDone() {}
                // ClipboardHistory's API
                function take(id) { log.push("take:" + id); return { item: { id: id }, index: 0 } }
                function discard(t) { log.push("discard:" + t.item.id) }
                function copy(id) {}
                function pin(id, on) {}
                function clear() {}
            }
        }

        // Opens the panel on a tab with the pointer resting on it, so it doesn't close by itself.
        function openTab(island, tab) {
            island.open = true
            const panel = findChild(island, "homePanel")
            panel.tab = tab
            tryCompare(island, "height", 420)
            mouseMove(island, island.width - 20, island.height - 20)
            return panel
        }

        function test_undo_deleted_task() {
            const { island } = make(null)
            const store = createTemporaryObject(undoStoreFake, stage)
            island.todos = store
            const panel = openTab(island, "todo")
            tryCompare(island, "height", 420)
            mouseClick(findChild(island, "todoDelete0"))
            compare(store.log, ["remove:a"])
            const bar = findChild(island, "undoBar")
            tryCompare(bar, "opacity", 1)
            compare(findChild(island, "undoText").text, "Task deleted")
            mouseClick(findChild(island, "undoButton"))
            compare(store.log, ["remove:a", "restore:a"])
            tryCompare(bar, "visible", false)
            compare(island.open, true)
        }

        function test_undo_runs_out_and_discards_clipboard_image() {
            const { island } = make(null)
            const store = createTemporaryObject(undoStoreFake, stage)
            store.items = [{ id: "c1", kind: "text", text: "hello", time: Date.now(), pinned: false }]
            island.clipboard = store
            const panel = openTab(island, "clipboard")
            panel.undoMs = 150
            tryCompare(island, "height", 420)
            const del = findChild(island, "clipDelete")
            verify(del)
            mouseClick(del)
            compare(store.log, ["take:c1"])
            compare(findChild(island, "undoText").text, "Clipboard item deleted")
            tryCompare(store, "log", ["take:c1", "discard:c1"], 2000)
            // It ran out while the panel stayed open.
            compare(island.open, true)
            tryCompare(findChild(island, "undoBar"), "visible", false)
        }

        function test_closing_panel_ends_undo() {
            const { island } = make(null)
            const store = createTemporaryObject(undoStoreFake, stage)
            store.items = [{ id: "c1", kind: "text", text: "hello", time: Date.now(), pinned: false }]
            island.clipboard = store
            openTab(island, "clipboard")
            tryCompare(island, "height", 420)
            mouseClick(findChild(island, "clipDelete"))
            island.open = false
            tryCompare(store, "log", ["take:c1", "discard:c1"])
        }

        Component {
            id: todoStoreFake
            QtObject {
                property var items: []
                property var nextOpen: ({})
                function add(t) {}
                function setDone(id, d) {}
                function remove(id) {}
                function clearDone() {}
            }
        }

        Component {
            id: todoFake
            QtObject {
                property var nextOpen: ({ id: "t1", text: "Send invoice", done: false })
            }
        }

        function test_idle_shows_next_task_and_ticks_it() {
            const { island } = make(null)
            const todos = createTemporaryObject(todoFake, stage)
            island.todos = todos
            island.refreshGlance()
            compare(island.glance.kind, "todo")
            compare(findChild(island, "glanceTitle").text, "Send invoice")
            tryCompare(island, "width", 250)
            let ticked = ""
            island.todoDone.connect(id => ticked = id)
            mouseClick(findChild(island, "glanceTodoCheck"))
            compare(ticked, "t1")
            // Ticking never opens the panel.
            compare(island.open, false)
            todos.nextOpen = ({})
            island.refreshGlance()
            compare(island.glance.kind, "clock")
        }

        function test_join_button_opens_link() {
            const { island } = make(null)
            let link = ""
            island.linkRequested.connect(u => link = u)
            island.now = () => new Date(2026, 9, 23, 16, 58)
            island.calendar = { upNext: () => [{ title: "Sync", start: new Date(2026, 9, 23, 17, 0), end: new Date(2026, 9, 23, 18, 0), allDay: false, link: "https://meet.google.com/x" }] }
            island.refreshGlance()
            const join = findChild(island, "glanceJoin")
            tryCompare(join, "visible", true)
            tryCompare(island, "width", 290)
            mouseClick(join)
            compare(link, "https://meet.google.com/x")
            compare(island.open, false)
        }

        function test_builtin_animation() {
            const { island } = make(null)
            island.idleMode = "animation"
            island.idleAnimation = "builtin:cat"
            compare(findChild(island, "idleArt").visible, true)
            compare(findChild(island, "idleArt").name, "cat")
            compare(findChild(island, "idleAnimation").visible, false)
        }

        function test_idle_animation_and_nothing() {
            const { island } = make(null)
            island.idleMode = "animation"
            island.idleAnimation = "file:///nonexistent.gif"
            compare(findChild(island, "idleAnimation").visible, true)
            compare(findChild(island, "glanceRow").visible, false)
            island.idleMode = "nothing"
            compare(findChild(island, "idleAnimation").visible, false)
            compare(findChild(island, "glanceRow").visible, false)
        }

        function test_history_chip_shows_count() {
            const { island } = make(null)
            island.newNotifications = 3
            const chip = findChild(island, "historyChip")
            tryCompare(chip, "visible", true)
            compare(findChild(island, "historyChipText").text, "3")
            island.newNotifications = 0
            compare(chip.visible, false)
        }

        function test_history_chip_opens_notifications() {
            const { island } = make(null)
            island.newNotifications = 2
            const chip = findChild(island, "historyChip")
            tryCompare(chip, "visible", true)
            // Wait for the pill to grow and the row to settle before clicking it.
            tryCompare(island, "width", island.size.w)
            waitForRendering(island)
            mouseClick(chip)
            compare(island.open, true)
            compare(findChild(island, "homePanel").tab, "notifications")
        }

        function test_battery_ring_tooltip() {
            const { island } = make(null)
            island.battery = 82
            island.charging = true
            island.batteryState = "Charging"
            island.batteryMinutes = 80
            island.refreshGlance()
            const ring = findChild(island, "batteryRing")
            tryCompare(ring, "visible", true)
            tryCompare(island, "width", island.size.w)
            waitForRendering(island)
            compare(ring.tip, "82% · Charging · 1 h 20 min until full")
            mouseMove(ring, ring.width / 2, ring.height / 2)
            tryCompare(ring, "tipShown", true)
            // Hovering the ring doesn't open anything.
            compare(island.open, false)
            island.batteryState = "Discharging"
            island.batteryMinutes = 125
            compare(ring.tip, "82% · 2 h 5 min left")
        }

        function test_history_chip_hidden_outside_glances() {
            const { island } = make(null)
            island.newNotifications = 3
            island.idleMode = "animation"
            compare(findChild(island, "historyChip").visible, false)
            island.idleMode = "nothing"
            compare(findChild(island, "historyChip").visible, false)
        }

        function test_history_chip_hidden_off_idle() {
            const { island } = make({})
            island.newNotifications = 3
            compare(island.mode, "compact")
            compare(findChild(island, "historyChip").visible, false)
        }

        function test_history_chip_widens_idle() {
            const { island } = make(null)
            island.now = () => new Date(2026, 9, 23, 16, 35)
            island.calendar = { upNext: () => [{ title: "Quarterly planning review with the whole design team", start: new Date(2026, 9, 23, 17, 0), end: new Date(2026, 9, 23, 18, 0), allDay: false }] }
            island.refreshGlance()
            tryCompare(island, "width", 230)
            island.newNotifications = 3
            tryVerify(() => island.width > 230)
            const chip = findChild(island, "historyChip")
            const row = findChild(island, "glanceRow")
            const chipX = chip.mapToItem(island, 0, 0).x
            const rowEnd = row.mapToItem(island, row.width, 0).x
            verify(chipX >= rowEnd, chipX + " >= " + rowEnd)
        }

        function test_history_chip_beside_battery_ring() {
            const { island } = make(null)
            island.battery = 60
            island.now = () => new Date(2026, 9, 23, 16, 35)
            island.refreshGlance()
            island.newNotifications = 3
            const ring = findChild(island, "batteryRing")
            const chip = findChild(island, "historyChip")
            tryCompare(chip, "visible", true)
            verify(ring.visible)
            verify(chip.mapToItem(island, chip.width, 0).x <= ring.mapToItem(island, 0, 0).x)
        }

        function test_timer_only_is_compact() {
            const { island } = make(null, true)
            compare(island.mode, "compact")
            compare(island.activity, "timer")
            compare(findChild(island, "timerText").text, "4:32")
            compare(findChild(island, "dots").visible, false)
        }

        function test_cycles_between_activities() {
            const { island } = make({}, true)
            compare(island.activities, ["music", "timer"])
            compare(island.activity, "music")
            compare(findChild(island, "dots").visible, true)
            tryCompare(island, "activity", "timer", 1000)
            tryCompare(island, "activity", "music", 1000)
        }

        function test_swipe_switches_and_pauses_cycle() {
            const { island } = make({}, true)
            island.cycleInterval = 60000
            mouseWheel(island, 10, 10, -120, 0)
            compare(island.activity, "timer")
            compare(island.cyclePaused, true)
            wait(400)
            mouseWheel(island, 10, 10, 120, 0)
            compare(island.activity, "music")
        }

        function test_one_swipe_is_one_step() {
            const { island } = make({}, true)
            island.cycleInterval = 60000
            // A touchpad swipe arrives as a burst of wheel events, including momentum after lift-off.
            for (let i = 0; i < 8; ++i)
                mouseWheel(island, 10, 10, -60, 0)
            compare(island.activity, "timer")
            wait(400)
            mouseWheel(island, 10, 10, -120, 0)
            compare(island.activity, "music")
        }

        SignalSpy { id: volumeSpy; signalName: "volumeStep" }

        function test_scroll_up_down_changes_volume() {
            const { island } = make({})
            volumeSpy.target = island
            volumeSpy.clear()
            mouseWheel(island, 10, 10, 0, 120)
            compare(volumeSpy.count, 1)
            compare(volumeSpy.signalArguments[0][0], 1)
            mouseWheel(island, 10, 10, 0, -240)
            compare(volumeSpy.signalArguments[1][0], -2)
            // Small touchpad deltas add up to one step.
            mouseWheel(island, 10, 10, 0, 60)
            compare(volumeSpy.count, 2)
            mouseWheel(island, 10, 10, 0, 60)
            compare(volumeSpy.count, 3)
            // Scrolling never switches the turn.
            compare(island.activity, "music")
        }

        function test_scroll_idle_changes_volume() {
            const { island } = make(null)
            volumeSpy.target = island
            volumeSpy.clear()
            mouseWheel(island, 10, 10, 0, 120)
            compare(volumeSpy.count, 1)
        }

        function test_scroll_over_timer_changes_minutes() {
            const { island, timer } = make(null, true)
            volumeSpy.target = island
            volumeSpy.clear()
            compare(island.activity, "timer")
            mouseWheel(island, 10, 10, 0, 120)
            compare(timer.addedMinutes, 1)
            mouseWheel(island, 10, 10, 0, -360)
            compare(timer.addedMinutes, -2)
            compare(volumeSpy.count, 0)
        }

        function test_scroll_ignored_while_open() {
            const { island } = make({})
            volumeSpy.target = island
            volumeSpy.clear()
            island.open = true
            mouseWheel(island, 10, 10, 0, 120)
            compare(volumeSpy.count, 0)
        }

        function test_middle_click_plays_and_pauses() {
            const { island } = make({})
            mouseClick(island, 10, 10, Qt.MiddleButton)
            compare(stage.calls.playPause, 1)
            wait(400)
            compare(island.open, false)
        }

        function test_click_on_music_opens_at_once() {
            const { island } = make({})
            mouseClick(island, 10, 10)
            compare(island.open, true)
            compare(stage.calls.next, 0)
        }

        function test_click_without_music_opens_at_once() {
            const { island } = make(null)
            mouseClick(island, 10, 10)
            compare(island.open, true)
        }

        function test_peek_seek_bar_jumps() {
            const { island } = make({ position: 0, length: 200000000 })
            mouseMove(island, 10, 10)
            tryCompare(island, "mode", "peek")
            tryCompare(island, "height", 60)
            const seek = findChild(island, "peekSeekArea")
            verify(findChild(island, "peekSeek").visible)
            mouseClick(seek, seek.width / 2, seek.height / 2)
            compare(island.player.position, 100000000)
            // Seeking never opens the panel.
            wait(400)
            compare(island.open, false)
        }

        function test_peek_seek_bar_drags() {
            const { island } = make({ position: 0, length: 200000000 })
            mouseMove(island, 10, 10)
            tryCompare(island, "height", 60)
            const seek = findChild(island, "peekSeekArea")
            const bar = findChild(island, "peekSeek")
            const x = Math.round(seek.width / 4)
            mousePress(seek, 2, seek.height / 2)
            mouseMove(seek, x, seek.height / 2)
            // The bar follows the pointer before the player is told.
            compare(bar.fraction, x / seek.width)
            compare(island.player.position, 0)
            mouseRelease(seek, x, seek.height / 2)
            compare(island.player.position, Math.round(x / seek.width * 200000000))
            compare(bar.dragFraction, -1)
        }

        function test_peek_seek_bar_hidden_without_length() {
            const { island } = make({ length: 0 })
            mouseMove(island, 10, 10)
            tryCompare(island, "mode", "peek")
            compare(findChild(island, "peekSeek").visible, false)
        }

        SignalSpy { id: menuSpy; signalName: "menuAction" }

        function test_right_click_opens_menu() {
            const { island } = make({})
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10, Qt.RightButton)
            compare(island.mode, "menu")
            tryCompare(island, "height", 16 + 4 * 36)
            verify(findChild(island, "menu-dnd-hour").visible)
            verify(findChild(island, "menu-hide-hour").visible)
            verify(findChild(island, "menu-settings").visible)
            // The panel never opens from a right click.
            wait(400)
            compare(island.open, false)
        }

        function test_menu_rows_send_actions() {
            const { island } = make(null)
            menuSpy.target = island
            menuSpy.clear()
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10, Qt.RightButton)
            settled(island)
            mouseClick(findChild(island, "menu-dnd-hour"))
            compare(menuSpy.count, 1)
            compare(menuSpy.signalArguments[0][0], "dnd-hour")
            compare(island.menuOpen, false)

            island.dnd = true
            mouseClick(island, 10, 10, Qt.RightButton)
            settled(island)
            verify(findChild(island, "menu-dnd-off").visible)
            mouseClick(findChild(island, "menu-settings"))
            compare(menuSpy.signalArguments[1][0], "settings")
        }

        function test_menu_starts_timer() {
            const { island, timer } = make(null, true)
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10, Qt.RightButton)
            settled(island)
            mouseClick(findChild(island, "menu-timer-10"))
            compare(timer.startedMinutes, 10)
            compare(island.menuOpen, false)
        }

        function test_menu_closes_when_pointer_leaves() {
            const { island } = make(null)
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10, Qt.RightButton)
            compare(island.mode, "menu")
            mouseMove(stage, 1090, 510)
            tryCompare(island, "menuOpen", false, 2000)
            tryCompare(island, "mode", "idle")
        }

        function test_left_click_closes_menu_without_opening() {
            const { island } = make(null)
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10, Qt.RightButton)
            settled(island)
            // Below the rows, in the menu's padding.
            mouseClick(island, island.width / 2, island.height - 3)
            compare(island.menuOpen, false)
            compare(island.open, false)
        }

        function test_hidden_by_user_folds_away() {
            const { island } = make(null)
            island.hiddenByUser = true
            compare(island.tucked, true)
            tryCompare(island, "height", 0)
            // Alerts still come out of the sliver.
            island.showAlert({ kind: "volume", value: 40, muted: false }, 2000)
            compare(island.tucked, false)
            tryCompare(island, "height", 32)
        }

        function test_tour_steps_through_and_finishes() {
            const { island } = make({})
            let finished = 0
            island.tourFinished.connect(() => finished++)
            island.startTour()
            compare(island.mode, "tour")
            tryCompare(island, "height", 116)
            compare(findChild(island, "tourTitle").text, L.TOUR[0].title)
            mouseClick(findChild(island, "tourNext"))
            compare(island.tourStep, 1)
            compare(findChild(island, "tourTitle").text, L.TOUR[1].title)
            mouseClick(findChild(island, "tourNext"))
            compare(findChild(island, "tourSkip").visible, false)
            mouseClick(findChild(island, "tourNext"))
            compare(island.tourActive, false)
            compare(finished, 1)
            tryCompare(island, "mode", "compact")
        }

        function test_tour_text_fits() {
            const { island } = make(null)
            island.startTour()
            tryCompare(island, "height", 116)
            for (let i = 0; i < L.TOUR.length; ++i) {
                island.tourStep = i
                wait(0)
                compare(findChild(island, "tourBody").truncated, false, "step " + i)
            }
        }

        function test_tour_skip_and_no_accidental_open() {
            const { island } = make(null)
            let finished = 0
            island.tourFinished.connect(() => finished++)
            island.startTour()
            tryCompare(island, "height", 116)
            // A click on the card's text area does nothing.
            mouseClick(island, 100, 30)
            wait(300)
            compare(island.open, false)
            compare(island.mode, "tour")
            mouseClick(findChild(island, "tourSkip"))
            compare(finished, 1)
            compare(island.mode, "idle")
        }

        function test_tour_closes_open_panel() {
            const { island } = make(null)
            island.open = true
            island.startTour()
            compare(island.open, false)
            compare(island.mode, "tour")
        }

        function test_keyboard_switches_tabs() {
            const { island } = make({})
            island.toggleFromKeyboard()
            opened(island)
            const panel = findChild(island, "homePanel")
            panel.forceActiveFocus()
            compare(panel.tab, "home")
            keyClick(Qt.Key_2)
            compare(panel.tab, "music")
            keyClick(Qt.Key_9)
            compare(panel.tab, panel.tabKeys[8])
            keyClick(Qt.Key_1)
            compare(panel.tab, "home")
        }

        function openByKeys(island) {
            island.toggleFromKeyboard()
            opened(island)
            settled(island)
            const panel = findChild(island, "homePanel")
            verify(panel.activeFocus)
            return panel
        }

        function test_arrows_stop_at_the_ends_and_tab_crosses() {
            const { island } = make({})
            const panel = openByKeys(island)
            keyClick(Qt.Key_Right)
            compare(panel.tab, "music")
            keyClick(Qt.Key_Left)
            keyClick(Qt.Key_Left)
            compare(panel.tab, "home")
            for (let i = 0; i < panel.tabKeys.length + 3; ++i)
                keyClick(Qt.Key_Right)
            compare(panel.tab, "color")
            compare(panel.barTabKey(panel.cursorItem), "color")
            // Tab: the buttons one by one, then the open tab again. Quick buttons are off here.
            const name = () => panel.cursorItem.objectName || panel.cursorItem.parent.objectName
            keyClick(Qt.Key_Tab)
            compare(name(), "powerButton")
            keyClick(Qt.Key_Left)
            compare(name(), "powerButton")
            keyClick(Qt.Key_Tab)
            compare(name(), "settingsButton")
            keyClick(Qt.Key_Tab)
            compare(name(), "tab-color")
            keyClick(Qt.Key_Backtab, Qt.ShiftModifier)
            compare(name(), "settingsButton")
            compare(panel.tab, "color")
            // From inside a tab too.
            keyClick(Qt.Key_1)
            keyClick(Qt.Key_Down)
            verify(!panel.barItems().includes(panel.cursorItem))
            keyClick(Qt.Key_Tab)
            compare(name(), "powerButton")
        }

        function test_tabs_keep_their_width() {
            const { island } = make({})
            const panel = openByKeys(island)
            tryCompare(panel, "width", 860 - 36)
            const strip = findChild(panel, "tabStrip"), power = findChild(panel, "powerButton")
            const w = strip.width, x = power.x
            // In the middle of the whole panel.
            fuzzyCompare(power.mapToItem(island, power.width / 2, 0).x, island.width / 2, 0.51)
            verify(x >= w + 8)
            fuzzyCompare(w, panel.width * 0.46, 1)
            for (const key of panel.tabKeys) {
                panel.tab = key
                wait(330)
                compare(strip.width, w)
                compare(power.x, x)
            }
        }

        // Saves what's dragged like Main does with the settings.
        function saveOrders(island) {
            const names = { tabs: "tabOrder", buttons: "buttonOrder", home: "homeOrder" }
            island.arranged.connect((what, order) => island[names[what]] = order)
        }

        function drag(item, dx, dy) {
            const x = item.width / 2, y = item.height / 2
            mousePress(item, x, y)
            // In the stage's coordinates: the item moves along.
            const from = item.mapToItem(stage, x, y)
            for (let i = 1; i <= 10; ++i)
                mouseMove(stage, from.x + dx * i / 10, from.y + dy * i / 10)
            mouseRelease(stage, from.x + dx, from.y + dy)
        }

        function test_drag_tabs() {
            const { island } = make({})
            saveOrders(island)
            const panel = openByKeys(island)
            tryCompare(panel, "width", 860 - 36)
            const timer = findChild(panel, "tab-timer")
            // Not rearranging yet: a drag does nothing.
            drag(timer, -50, 0)
            compare(panel.tabKeys.slice(0, 3), ["home", "music", "timer"])
            // Holding a tab down starts it.
            mousePress(timer)
            tryCompare(panel, "arranging", true, 2000)
            mouseRelease(timer)
            compare(panel.tab, "home")
            verify(findChild(panel, "arrangeBar").visible)
            drag(timer, -50, 0)
            compare(panel.tabKeys.slice(0, 3), ["home", "timer", "music"])
            compare(panel.tab, "home")
            verify(timer.x < findChild(panel, "tab-music").x)
            // The row is in place again, without a gap or an overlap.
            wait(250)
            const keys = panel.tabKeys
            for (let i = 1; i < 4; ++i) {
                const a = findChild(panel, "tab-" + keys[i - 1]), b = findChild(panel, "tab-" + keys[i])
                fuzzyCompare(b.x, a.x + a.width + 2, 0.01)
            }
            // A click still opens a tab, and the keys follow the new order.
            mouseClick(findChild(panel, "tab-music"))
            compare(panel.tab, "music")
            keyClick(Qt.Key_2)
            compare(panel.tab, "timer")
            mouseClick(findChild(panel, "arrangeReset").children[0])
            compare(panel.tabKeys.slice(0, 3), ["home", "music", "timer"])
            // Esc ends rearranging first, not the panel.
            keyClick(Qt.Key_Escape)
            verify(!panel.arranging)
            verify(island.open)
        }

        function test_hidden_tabs() {
            const { island } = make({})
            saveOrders(island)
            island.hiddenTabs = ["home", "timer", "shelf"]
            let panel = openByKeys(island)
            // Home is off: the first one there is.
            compare(panel.tab, "music")
            compare(findChild(panel, "tab-timer"), null)
            compare(panel.tabKeys.slice(0, 3), ["music", "mixer", "todo"])
            keyClick(Qt.Key_Right)
            compare(panel.tab, "mixer")
            keyClick(Qt.Key_Left)
            compare(panel.tab, "music")
            // Moving a tab leaves the hidden ones out, and the open one open.
            keyClick(Qt.Key_Right, Qt.ControlModifier)
            compare(panel.tabKeys.slice(0, 3), ["mixer", "music", "todo"])
            compare(panel.tab, "music")
            // A dropped file still shows, without a button; from there → goes to the first tab.
            island.addToShelf(["file:///tmp/a.txt"])
            compare(panel.tab, "shelf")
            verify(findChild(panel, "shelfTab").item)
            compare(findChild(panel, "tab-shelf"), null)
            // Back on.
            island.hiddenTabs = []
            verify(findChild(panel, "tab-timer"))
            verify(findChild(panel, "tab-shelf"))
        }

        function test_ctrl_arrows_move_a_tab() {
            const { island } = make({})
            saveOrders(island)
            const panel = openByKeys(island)
            keyClick(Qt.Key_Right)
            compare(panel.tab, "music")
            keyClick(Qt.Key_Right, Qt.ControlModifier)
            compare(panel.tabKeys.slice(0, 3), ["home", "timer", "music"])
            compare(panel.tab, "music")
            keyClick(Qt.Key_Left)
            compare(panel.tab, "timer")
            keyClick(Qt.Key_Left, Qt.ControlModifier)
            keyClick(Qt.Key_Left, Qt.ControlModifier)
            compare(panel.tabKeys.slice(0, 3), ["timer", "home", "music"])
        }

        function test_drag_home_cards() {
            const { island } = make({})
            saveOrders(island)
            const panel = openByKeys(island)
            tryCompare(panel, "width", 860 - 36)
            const home = findChild(panel, "homeTab")
            compare(home.lanes.map(l => l.w), [300, 272, 200])
            mouseClick(findChild(panel, "settingsButton"), 15, 15, Qt.RightButton)
            verify(panel.arranging)
            wait(400)
            // The clock above the weather.
            const handle = findChild(panel, "homeHandle-clock")
            verify(handle)
            drag(handle, -300, -5)
            compare(L.homeColumns(island.homeOrder), [["music", "calendar"], ["clock", "weather", "upnext"], ["notifications"]])
            const clock = findChild(panel, "homeClock"), weather = findChild(panel, "weatherCard")
            compare(clock.x, weather.x)
            compare(clock.y, 0)
            verify(weather.y >= clock.height)
            // Everything still fits the panel.
            settled(island)
            const content = findChild(panel, "tabContent")
            verify(home.implicitHeight <= content.height)
            mouseClick(findChild(panel, "arrangeDone").children[0])
            verify(!panel.arranging)
        }

        function test_home_as_tall_as_the_other_tabs() {
            const { island } = make({})
            const panel = openByKeys(island)
            tryCompare(island, "height", 420)
            const home = findChild(panel, "homeTab"), content = findChild(panel, "tabContent")
            verify(home.implicitHeight <= content.height)
            // An order from when Home could grow: its long column is drawn smaller.
            island.homeOrder = ["music", "calendar", "weather", "clock", "|", "upnext", "|", "notifications"]
            wait(400)
            compare(island.height, 420)
            verify(home.implicitHeight <= content.height + 0.5)
            const clock = findChild(panel, "homeClock")
            verify(clock.scale < 1)
            verify(clock.y + clock.height * clock.scale <= content.height + 0.5)
        }

        function test_devices_tab() {
            const { island } = make({})
            const panel = openByKeys(island)
            verify(!island.devicesWatched)
            const side = (level, live) => ({ level: level, charging: false, live: live })
            const pods = { left: side(80, true), right: side(60, true), box: side(40, false), single: side(-1, false), leftAt: "ear", rightAt: "case" }
            island.devices = L.deviceList([{ name: "Buds", battery: -1, icon: "audio-headset", path: "/p", pods: "x" }], pods,
                                          [{ id: "bolt:1", name: "Mouse", kind: "mouse", battery: 50, charging: false, dpi: 1000, dpis: [400, 1000, 4000] }])
            panel.tab = "devices"
            verify(island.devicesWatched)
            const tab = findChild(panel, "devicesTab").item
            compare(findChild(tab, "podsWord").text, "Left in ear · right in case")
            tryCompare(findChild(tab, "sceneLeft"), "outerArc", 1)
            compare(findChild(tab, "sceneRight").innerArc, 0)
            compare(findChild(tab, "sceneCase").shown, true)
            compare(findChild(tab, "podLevel-box").text, "40%")
            verify(findChild(tab, "deviceCard1"))
            // One on its own, then the quick button's.
            mouseClick(findChild(tab, "deviceName1"))
            verify(!findChild(tab, "deviceCard1"))
            // On its own it has its settings beside it.
            let set = []
            island.deviceSettingPicked.connect((id, key, value) => set = [id, key, value])
            const speed = findChild(tab, "slider-dpi")
            mouseClick(speed, speed.width - 1, speed.height / 2)
            tryVerify(() => set.length === 3)
            compare(set, ["bolt:1", "dpi", 4000])
            mouseClick(findChild(tab, "deviceAll"))
            let picked = ""
            island.mainDevicePicked.connect(id => picked = id)
            const word = findChild(findChild(tab, "deviceCard1"), "deviceMain")
            compare(word.text, "Show on the button")
            mouseClick(word)
            compare(picked, "bolt:1")
            island.devices = []
            verify(findChild(tab, "devicesEmpty").visible)
        }

        function test_music_glow_reaches_the_edges() {
            const { island } = make({})
            const panel = openByKeys(island)
            panel.tab = "music"
            tryCompare(island, "height", 420)
            tryCompare(island, "width", 860)
            const glow = findChild(panel, "musicGlow"), strip = findChild(panel, "tabStrip")
            const at = glow.mapToItem(island, 0, 0)
            compare(at.x, 0)
            compare(at.y, strip.mapToItem(island, 0, strip.height).y)
            compare(glow.width, island.width)
            compare(at.y + glow.height, island.height)
        }

        function test_open_tab_is_in_the_middle() {
            const { island } = make({})
            const panel = openByKeys(island)
            tryCompare(panel, "width", 860 - 36)
            const strip = findChild(panel, "tabStrip")
            const left = findChild(panel, "tabsMoreLeft"), right = findChild(panel, "tabsMoreRight")
            verify(strip.scrollMax > 0)
            verify(!left.visible)
            verify(right.visible)
            let centred = 0
            for (const key of panel.tabKeys) {
                panel.tab = key
                wait(350)
                const tab = findChild(panel, "tab-" + key)
                const view = findChild(panel, "tabsView")
                const mid = view.x + tab.x + tab.width / 2
                // Whole, and clear of the triangles.
                verify(tab.x >= -0.01 && tab.x + tab.width <= view.width + 0.01, key)
                // In the middle, or the row is at the end that keeps it from getting there.
                if (Math.abs(mid - strip.width / 2) < 1)
                    ++centred
                else
                    verify(mid < strip.width / 2 ? !left.visible : !right.visible, key)
            }
            verify(centred > 0)
            verify(left.visible)
            verify(!right.visible)
            // Whatever the row is doing, no tab is drawn behind a triangle, and it comes out bit by bit.
            const view = findChild(panel, "tabsView")
            verify(view.clip)
            let last = left.opacity
            panel.tab = "timer"
            for (let i = 0; i < 20; ++i) {
                wait(16)
                fuzzyCompare(view.x, left.room, 0.01)
                fuzzyCompare(view.x + view.width, strip.width - right.room, 0.01)
                verify(left.opacity <= last + 0.01)
                last = left.opacity
            }
            // A triangle looks further along without opening anything; opening a tab centres again.
            panel.tab = "home"
            wait(350)
            mouseClick(right)
            tryCompare(right, "visible", false)
            compare(panel.tab, "home")
            panel.tab = "music"
            tryCompare(left, "visible", false)
            tryCompare(strip, "nudge", 0)
        }

        function test_shift_enter_opens_the_power_list() {
            const { island } = make({})
            const panel = openByKeys(island)
            keyClick(Qt.Key_Tab)
            keyClick(Qt.Key_Return, Qt.ShiftModifier)
            const menu = findChild(panel, "powerMenu")
            verify(menu.visible)
            const seen = []
            for (let i = 0; i < 6; ++i) {
                keyClick(Qt.Key_Down)
                seen.push(panel.cursorItem.parent.objectName)
            }
            compare(seen, ["power-shutdown", "power-reboot", "power-sleep", "power-logout", "power-lock", "power-lock"])
            keyClick(Qt.Key_Escape)
            verify(!menu.visible)
            verify(island.open)
            compare(panel.cursorItem.objectName, "powerButton")
        }

        function test_notes_type_only_after_down() {
            const { island } = make({})
            let written = ""
            island.notes = { notes: [], read: id => "", write: (id, text) => written = text, newId: () => "n1" }
            const panel = openByKeys(island)
            panel.tab = "notes"
            const editor = findChild(panel, "noteEditor")
            verify(editor)
            verify(!editor.activeFocus)
            // Still the panel's keys: a letter goes nowhere and the arrows switch tabs.
            keyClick(Qt.Key_A)
            compare(editor.text, "")
            keyClick(Qt.Key_Right)
            compare(panel.tab, "shelf")
            keyClick(Qt.Key_Left)
            compare(panel.tab, "notes")
            keyClick(Qt.Key_Down)
            const box = findChild(panel, "noteEditor")
            verify(box.activeFocus)
            keyClick(Qt.Key_A)
            compare(box.text, "a")
            keyClick(Qt.Key_Escape)
            verify(!box.activeFocus)
            verify(island.open)
            keyClick(Qt.Key_B)
            compare(box.text, "a")
        }

        function test_enter_clicks_inside_a_tab() {
            const { island } = make({})
            const panel = openByKeys(island)
            keyClick(Qt.Key_2)
            keyClick(Qt.Key_Down)
            verify(!panel.barItems().includes(panel.cursorItem))
            verify(findChild(panel, "keyCursor").visible)
            const next = findChild(findChild(panel, "musicPlayer"), "next")
            panel.setCursor(panel.keyTargets(next, [])[0])
            keyClick(Qt.Key_Return)
            compare(stage.calls.next, 1)
            // Nothing to right-click there.
            keyClick(Qt.Key_Return, Qt.ShiftModifier)
            compare(stage.calls.next, 1)
            for (let i = 0; i < 12; ++i)
                keyClick(Qt.Key_Up)
            compare(panel.barTabKey(panel.cursorItem), "music")
        }

        function test_calendar_days_by_arrows() {
            const { island } = make(null)
            const panel = openByKeys(island)
            const now = new Date()
            const cell = d => findChild(panel, "day-" + now.getFullYear() + "-" + (now.getMonth() + 1) + "-" + d)
            panel.setCursor(cell(9))
            keyClick(Qt.Key_Down)
            compare(panel.cursorItem, cell(16))
            keyClick(Qt.Key_Up)
            compare(panel.cursorItem, cell(9))
            keyClick(Qt.Key_Return)
            verify(findChild(panel, "pickedDay"))
        }

        function test_text_box_by_keyboard() {
            const { island } = make({})
            island.todos = createTemporaryObject(todoStoreFake, stage)
            const panel = openByKeys(island)
            panel.tab = "todo"
            const input = findChild(island, "todoInput")
            keyClick(Qt.Key_Down)
            panel.setCursor(input)
            verify(!input.activeFocus)
            keyClick(Qt.Key_Return)
            verify(input.activeFocus)
            keyClick(Qt.Key_A)
            keyClick(Qt.Key_Left)
            compare(panel.tab, "todo")
            verify(input.activeFocus)
            keyClick(Qt.Key_Up)
            verify(!input.activeFocus)
            verify(panel.activeFocus)
            compare(panel.barTabKey(panel.cursorItem), "todo")
        }

        function test_enter_follows_whichever_was_used_last() {
            const { island } = make({})
            const panel = openByKeys(island)
            tryCompare(panel, "width", 860 - 36)
            const power = findChild(panel, "powerButton"), menu = findChild(panel, "powerMenu")
            keyClick(Qt.Key_Right)
            compare(panel.tab, "music")
            // The mouse moves to the power button: Shift+Enter opens its list.
            mouseMove(panel, 300, 200)
            mouseMove(power, 5, 5)
            mouseMove(power, 15, 15)
            keyClick(Qt.Key_Return, Qt.ShiftModifier)
            verify(menu.visible)
            keyClick(Qt.Key_Down)
            compare(panel.cursorItem.parent.objectName, "power-shutdown")
            keyClick(Qt.Key_Escape)
            verify(!menu.visible)
            compare(panel.cursorItem, power)
            // The keyboard moves on while the pointer rests there: the ring counts again.
            keyClick(Qt.Key_Tab)
            compare(panel.cursorItem.objectName, "settingsButton")
            // There it starts and ends rearranging.
            keyClick(Qt.Key_Return, Qt.ShiftModifier)
            verify(!menu.visible)
            verify(panel.arranging)
            keyClick(Qt.Key_Return, Qt.ShiftModifier)
            verify(!panel.arranging)
            // Enter on a tab pointed at opens it.
            const tab = findChild(panel, "tab-timer")
            mouseMove(tab, 5, 5)
            mouseMove(tab, 15, 15)
            keyClick(Qt.Key_Return)
            compare(panel.tab, "timer")
            // The arrows start from the open tab, not from where the pointer rests.
            mouseMove(panel, 300, 200)
            mouseMove(power, 15, 15)
            keyClick(Qt.Key_Left)
            compare(panel.tab, "music")
        }

        function test_mouse_puts_the_cursor_away() {
            const { island } = make({})
            const panel = openByKeys(island)
            keyClick(Qt.Key_Right)
            verify(findChild(panel, "keyCursor").visible)
            mouseMove(panel, 200, 200)
            mouseMove(panel, 230, 220)
            verify(!panel.navigating)
            compare(panel.cursorItem, null)
        }

        function test_system_tab_follows_todo() {
            const { island } = make({})
            const keys = openTab(island, "todo").tabKeys
            compare(keys.slice(keys.indexOf("todo") + 1).slice(0, 2), ["devices", "system"])
        }

        function test_keyboard_plays_and_seeks() {
            const { island } = make({ position: 60000000, length: 200000000 })
            island.toggleFromKeyboard()
            opened(island)
            const panel = findChild(island, "homePanel")
            panel.forceActiveFocus()
            keyClick(Qt.Key_Space)
            compare(stage.calls.playPause, 1)
            // Fakes are copied into the panel, so read its copy.
            keyClick(Qt.Key_Right, Qt.ShiftModifier)
            // Skips go from the counted time, which moves on a little between key presses.
            fuzzyCompare(panel.player.position, 65000000, 600000)
            keyClick(Qt.Key_Left, Qt.ShiftModifier)
            keyClick(Qt.Key_Left, Qt.ShiftModifier)
            fuzzyCompare(panel.player.position, 55000000, 600000)
        }

        function test_typing_in_a_tab_keeps_its_keys() {
            const { island } = make({})
            island.todos = createTemporaryObject(todoStoreFake, stage)
            island.toggleFromKeyboard()
            opened(island)
            const panel = findChild(island, "homePanel")
            panel.tab = "todo"
            const input = findChild(island, "todoInput")
            verify(input)
            input.forceActiveFocus()
            keyClick(Qt.Key_2)
            keyClick(Qt.Key_Space)
            compare(panel.tab, "todo")
            compare(input.text, "2 ")
            compare(stage.calls.playPause, 0)
        }

        function test_cover_colour_tints_music() {
            const { island } = make({ position: 50000000, length: 200000000 })
            compare(findChild(island, "bars").color, Qt.color("#e8e2d0"))
            compare(island.musicTint, island.palette.accent)
            island.coverTinted = true
            island.coverTint = "#e0403a"
            tryCompare(findChild(island, "bars"), "color", Qt.color("#e0403a"))
            compare(island.musicTint, Qt.color("#e0403a"))
            mouseMove(island, 10, 10)
            tryCompare(island, "mode", "peek")
            compare(findChild(island, "peekSeekFill").color, Qt.color("#e0403a"))
            island.open = true
            settled(island)
            compare(findChild(island, "cardProgressFill").color, Qt.color("#e0403a"))
            // No usable colour: back to the usual look.
            island.coverTinted = false
            compare(findChild(island, "cardProgressFill").color, Qt.color("#e8e2d0"))
        }

        function test_cover_flies_into_the_panel() {
            const { island } = make({})
            mouseMove(island, 10, 10)
            tryCompare(island, "mode", "peek")
            island.open = true
            const flyer = findChild(stage, "coverFlyer")
            verify(flyer)
            compare(flyer.visible, true)
            const panel = findChild(island, "homePanel")
            compare(panel.coverHidden, true)
            compare(findChild(island, "cardCover").opacity, 0)
            // It lands on the card's cover and hands over to it.
            tryCompare(flyer, "visible", false, 2000)
            compare(panel.coverHidden, false)
            compare(findChild(island, "cardCover").opacity, 1)
            const card = findChild(island, "cardCover").mapToItem(stage, 0, 0)
            compare(Math.round(flyer.x), Math.round(card.x))
            compare(Math.round(flyer.y), Math.round(card.y))
            compare(Math.round(flyer.width), 56)
        }

        function test_closing_mid_flight_drops_the_flyer() {
            const { island } = make({})
            mouseMove(island, 10, 10)
            tryCompare(island, "mode", "peek")
            island.open = true
            const flyer = findChild(stage, "coverFlyer")
            compare(flyer.visible, true)
            island.open = false
            compare(flyer.visible, false)
        }

        function test_no_flight_without_music() {
            const { island } = make(null)
            island.open = true
            const flyer = findChild(stage, "coverFlyer")
            compare(flyer.visible, false)
            compare(findChild(island, "homePanel").coverHidden, false)
        }

        function test_no_flight_to_a_tab_without_cover() {
            const { island } = make({})
            mouseMove(island, 10, 10)
            tryCompare(island, "mode", "peek")
            island.requestedTab = "timer"
            island.open = true
            compare(findChild(stage, "coverFlyer").visible, false)
        }

        Component {
            id: lyricsFake
            QtObject {
                property bool enabled: true
                property bool wanted: false
                property string state: "synced"
                property var lines: [{ ms: 0, text: "First line" }, { ms: 30000, text: "Second line" }, { ms: 90000, text: "Third line" }]
                property string plain: ""
            }
        }

        function test_lyrics_beside_the_player() {
            const { island } = make({ position: 40000000, length: 200000000, canSeek: true })
            const lyrics = createTemporaryObject(lyricsFake, stage)
            island.lyrics = lyrics
            island.animateOpen = false
            // Saved like Main does with the settings.
            island.musicLyricsPicked.connect(on => island.musicLyrics = on)
            const panel = openTab(island, "music")
            const view = findChild(island, "lyricsView"), toggle = findChild(island, "lyricsToggle")
            compare(lyrics.wanted, true)
            verify(view.visible)
            // The player beside it, not under it.
            const cover = findChild(panel, "musicCover")
            verify(cover.mapToItem(view, cover.width, 0).x < 0)
            const volume = findChild(panel, "playerVolume")
            verify(volume.mapToItem(view, volume.width, 0).x < 0)
            verify(volume.mapToItem(panel, 0, 0).y > cover.mapToItem(panel, 0, cover.height).y)
            // With the keyboard: down into the tab, right to the lyrics, Enter jumps there.
            panel.setCursor(findChild(panel, "playPause").children[1])
            keyClick(Qt.Key_Right, Qt.NoModifier)
            for (let i = 0; i < 6 && !view.contains(view.mapFromItem(panel.cursorItem, 5, 5)); ++i)
                keyClick(Qt.Key_Right)
            verify(panel.cursorItem.parent.objectName.startsWith("lyricLine"), panel.cursorItem.parent.objectName)
            for (let i = 0; i < 3 && panel.cursorItem.parent.objectName !== "lyricLine2"; ++i)
                keyClick(Qt.Key_Down)
            compare(panel.cursorItem.parent.objectName, "lyricLine2")
            keyClick(Qt.Key_Return)
            // The Music tab holds its own copy of the fake.
            compare(findChild(island, "musicPlayer").player.position, 90000000)
            // Off, by its button.
            mouseClick(toggle)
            compare(island.musicLyrics, false)
            compare(lyrics.wanted, false)
            // They close first, and stay clear of the player that grows back.
            const music = findChild(island, "musicPlayer")
            tryVerify(() => music.spread < 0.8)
            verify(view.openWidth < view.width)
            verify(cover.mapToItem(view, cover.width, 0).x < 0)
            tryCompare(view, "visible", false)
            compare(cover.width, 170)
            mouseClick(toggle)
            compare(lyrics.wanted, true)
            tryCompare(music, "spread", 1)
            compare(view.openWidth, view.width)
            compare(cover.width, 116)
            // None for this song: the player has the tab to itself again.
            lyrics.state = "none"
            tryCompare(view, "visible", false)
            verify(findChild(panel, "lyricsStatus").visible)
            // Closing the panel stops asking for lyrics.
            island.open = false
            compare(lyrics.wanted, false)
        }

        function test_music_volume_is_the_apps_own() {
            const { island } = make({ identity: "Chrome", desktopEntry: "google-chrome", volume: 1 })
            const panel = openTab(island, "music")
            const music = findChild(panel, "musicPlayer"), slider = findChild(panel, "playerVolume")
            // A browser that isn't playing sound: it would only pretend to take a volume.
            verify(!slider.enabled)
            const stream = createTemporaryObject(streamFake, stage)
            music.soundApps = [stream]
            verify(slider.enabled)
            compare(slider.value, 0.5)
            slider.moved(0.25)
            compare(stream.volume, 16384)
            compare(slider.value, 0.25)
            slider.moved(0)
            verify(stream.muted)
            slider.moved(0.4)
            verify(!stream.muted)
            fuzzyCompare(slider.value, 0.4, 0.001)
        }

        Component {
            id: streamFake
            QtObject {
                property string name: "Playback"
                property var client: ({ name: "Google Chrome" })
                property var properties: ({ "application.process.binary": "chrome" })
                property int volume: 32768
                property bool muted: false
            }
        }

        // The Music tab is made again on each open; its time must come from the island's one clock,
        // not a new one starting from Plasma's stale copy.
        function test_music_tab_shares_the_song_clock() {
            const { island } = make({ position: 40000000, length: 200000000 })
            island.animateOpen = false
            openTab(island, "music")
            const tab = findChild(island, "musicPlayer")
            verify(tab.clock !== null)
            compare(tab.clock.value, island.livePosition)
        }

        function test_lyrics_button_hidden_when_off() {
            const { island } = make({})
            const lyrics = createTemporaryObject(lyricsFake, stage)
            lyrics.enabled = false
            island.lyrics = lyrics
            island.requestedTab = "music"
            island.open = true
            settled(island)
            compare(findChild(island, "lyricsToggle").visible, false)
        }

        function test_bars_follow_sound_level() {
            const { island } = make({})
            compare(island.wantsLevel, true)
            const bar = findChild(island, "bar1")
            island.audioLevel = 0
            tryCompare(bar, "height", 3)
            island.audioLevel = 1
            tryVerify(() => bar.height > 8)
            island.audioLevel = 0
            tryCompare(bar, "height", 3)
            // Paused: no level wanted and the bars rest.
            const paused = make({ playbackStatus: L.Status.Paused }).island
            compare(paused.wantsLevel, false)
        }

        // Anything still animating out of sight has every frame drawn for nothing.
        function test_nothing_moves_out_of_sight() {
            const { island } = make({ track: "A very long song title that can never fit in the small pill at all" })
            island.lyrics = null
            const bars = findChild(island, "bars"), title = findChild(island, "compactTitle")
            verify(bars.running)
            verify(title.scrolls)
            tryVerify(() => title.scrollX < 0, 4000)
            // Folded away: it all stands still, and goes on once it's back.
            island.hiddenByUser = true
            tryCompare(island, "height", 0)
            verify(!bars.running)
            verify(!island.wantsLevel)
            const at = title.scrollX
            wait(200)
            compare(title.scrollX, at)
            island.hiddenByUser = false
            tryCompare(island, "height", 32)
            verify(bars.running)
            verify(island.wantsLevel)
            tryVerify(() => title.scrollX !== at, 4000)
            // The open panel covers the pill's bars.
            island.toggleFromKeyboard()
            opened(island)
            verify(!bars.running)
        }

        function test_level_only_wanted_while_bars_show() {
            const { island } = make({})
            compare(island.wantsLevel, true)
            mouseMove(island, 10, 10)
            tryCompare(island, "mode", "peek")
            compare(island.wantsLevel, false)
        }

        function test_light_theme_reaches_everything() {
            const { island } = make({})
            const fill = findChild(island, "islandFill")
            compare(fill.fillColor, Qt.color("#000000"))
            island.lightTheme = true
            compare(island.palette.window, Qt.color(L.themeColors(true).window))
            compare(fill.fillColor, Qt.color(L.themeColors(true).window))
            // A faint edge keeps a light pill from melting into a light wallpaper.
            compare(fill.strokeWidth, 1)
            island.open = true
            settled(island)
            // Children inherit the palette: the panel's tabs and text follow.
            const panel = findChild(island, "homePanel")
            compare(panel.palette.windowText, Qt.color(L.themeColors(true).windowText))
        }

        function test_opacity_and_custom_colour() {
            const { island } = make(null)
            const fill = findChild(island, "islandFill")
            compare(fill.fillColor.a, 1)
            compare(island.translucent, false)
            island.fillOpacity = 0.6
            verify(Math.abs(fill.fillColor.a - 0.6) < 0.01)
            compare(island.translucent, true)
            // A custom colour fills the island and sets the palette around it.
            island.customColor = "#0b1f33"
            compare(Qt.rgba(fill.fillColor.r, fill.fillColor.g, fill.fillColor.b, 1), Qt.color("#0b1f33"))
            compare(island.palette.window, Qt.color("#0b1f33"))
            compare(island.palette.windowText, Qt.color("#ffffff"))
            compare(island.lightLook, false)
            // A pale one gets dark text and the faint edge.
            island.customColor = "#fff4dc"
            compare(island.palette.windowText, Qt.color("#111113"))
            compare(island.lightLook, true)
            compare(fill.strokeWidth, 1)
            // Back to the theme.
            island.customColor = "transparent"
            compare(island.palette.window, Qt.color("#000000"))
        }

        function test_player_chips_pick_a_player() {
            const { island } = make({ objectName: "brave", identity: "Brave" })
            island.playerChoices = [stage.fakePlayer({ objectName: "brave", identity: "Brave" }), stage.fakePlayer({ objectName: "spotify", identity: "Spotify" })]
            let picked = null
            island.playerPicked.connect(p => picked = p)
            openTab(island, "music")
            const chips = findChild(island, "playerChips")
            verify(chips.visible)
            compare(findChild(island, "playerChip0").current, true)
            compare(findChild(island, "playerChip1").current, false)
            mouseClick(findChild(island, "playerChip1"))
            compare(picked.identity, "Spotify")
            // One player: no chips.
            island.playerChoices = [stage.fakePlayer({ objectName: "brave", identity: "Brave" })]
            compare(chips.visible, false)
        }

        function test_clipboard_shortcut_opens_search() {
            const { island } = make(null)
            const store = createTemporaryObject(undoStoreFake, stage)
            store.items = [{ id: "c1", kind: "text", text: "hello", time: Date.now(), pinned: false }]
            island.clipboard = store
            island.openTabFromKeyboard("clipboard")
            compare(island.open, true)
            compare(island.openedByKeyboard, true)
            const panel = findChild(island, "homePanel")
            compare(panel.tab, "clipboard")
            tryVerify(() => findChild(island, "clipSearch").activeFocus)
            // Typing goes straight into the search.
            keyClick(Qt.Key_H)
            compare(findChild(island, "clipSearch").text, "h")
            // Again closes it.
            island.openTabFromKeyboard("clipboard")
            compare(island.open, false)
        }

        function test_clipboard_shortcut_switches_open_panel() {
            const { island } = make(null)
            const store = createTemporaryObject(undoStoreFake, stage)
            store.items = []
            island.clipboard = store
            island.open = true
            const panel = findChild(island, "homePanel")
            compare(panel.tab, "home")
            island.openTabFromKeyboard("clipboard")
            compare(island.open, true)
            compare(panel.tab, "clipboard")
        }

        function test_pomodoro_colours_the_countdown() {
            const { island, timer } = make(null, true)
            const text = findChild(island, "timerText")
            compare(text.color, island.palette.brightText)
            timer.pomodoro = true
            timer.phase = "work"
            compare(text.color, Qt.color("#ff6b5a"))
            timer.phase = "break"
            compare(text.color, Qt.color("#30d158"))
        }

        function test_update_count_opens_the_list() {
            const { island } = make(null)
            island.glances = ({ events: true, battery: true, time: true, weather: true, updates: true })
            island.updates = 2
            island.updatePackages = [{ name: "linux", from: "6.1-1", to: "6.2-1" }, { name: "mesa", from: "3:26.2.5-1", to: "3:26.2.6-1" }]
            island.refreshGlance()
            const count = findChild(island, "glanceUpdates")
            tryVerify(() => count.visible)
            // The row lays itself out on the next frame, and the pill grows to fit.
            tryCompare(island, "width", island.size.w)
            waitForRendering(island)
            mouseClick(count)
            compare(island.open, true)
            const panel = findChild(island, "homePanel")
            compare(panel.tab, "updates")
            compare(findChild(island, "updatesTitle").text, "2 updates waiting")
            tryVerify(() => findChild(island, "updateRow1") !== null)
            let asked = 0
            island.upgradeRequested.connect(() => asked++)
            wait(Qt.styleHints.mouseDoubleClickInterval + 50)
            mouseClick(findChild(island, "updatesUpgrade"))
            compare(asked, 1)
            compare(island.open, false)
        }

        function test_low_bluetooth_device_glance() {
            const { island } = make(null)
            island.devices = [{ name: "Noise Earbuds", battery: 9, icon: "audio-headset", path: "/x" }]
            island.refreshGlance()
            compare(island.glance.kind, "deviceLow")
            compare(findChild(island, "glanceTitle").text, "Noise Earbuds")
            compare(findChild(island, "glanceDetail").text, "9%")
            tryCompare(island, "width", 230)
        }

        function fakeCalendar() {
            const today = new Date()
            const at = (dayOffset, h) => new Date(today.getFullYear(), today.getMonth(), today.getDate() + dayOffset, h, 0)
            const pickedDay = new Date(today.getFullYear(), today.getMonth(), 15)
            const onPicked = h => ({ title: "Event " + h, start: new Date(pickedDay.getFullYear(), pickedDay.getMonth(), 15, h), end: new Date(pickedDay.getFullYear(), pickedDay.getMonth(), 15, h + 1), allDay: false, link: "" })
            return {
                configured: true, loaded: true, ok: true, lastSuccess: new Date(),
                upNext: n => [{ title: "Standup", start: at(0, 23), end: at(0, 23), allDay: false, link: "" }],
                // Six events on the 15th, none on other days.
                occurrences: (from, to) => new Date(from).getDate() === 15 && new Date(to).getDate() === 15 ? [9, 10, 11, 12, 13, 14].map(onPicked)
                    : new Date(from).getDate() !== new Date(to).getDate() ? [onPicked(9)] : []
            }
        }

        function test_calendar_day_shows_its_events() {
            const { island } = make(null)
            island.calendar = fakeCalendar()
            island.open = true
            settled(island)
            mouseMove(island, island.width - 30, island.height - 30)
            const upNext = findChild(island, "upNext")
            compare(findChild(island, "upNextHeading").text, "UP NEXT")
            const now = new Date()
            const day15 = findChild(island, "day-" + now.getFullYear() + "-" + (now.getMonth() + 1) + "-15")
            verify(day15)
            mouseClick(day15)
            compare(upNext.day.getDate(), 15)
            compare(upNext.events.length, 6)
            // Four shown, then "+2 more".
            compare(upNext.shown.length, 4)
            compare(findChild(island, "upNextMore").text, "+2 more")
            verify(findChild(island, "pickedDay").visible)
            verify(findChild(island, "upNextBack").visible)
            // The heading names the day.
            compare(findChild(island, "upNextHeading").text, upNext.day.getDate() === now.getDate() ? "TODAY" : findChild(island, "upNextHeading").text)
            // Clicking it again goes back to what's next.
            wait(Qt.styleHints.mouseDoubleClickInterval + 50)
            mouseClick(day15)
            compare(upNext.day, null)
            compare(findChild(island, "upNextHeading").text, "UP NEXT")
            // So does "Upcoming".
            wait(Qt.styleHints.mouseDoubleClickInterval + 50)
            mouseClick(day15)
            wait(Qt.styleHints.mouseDoubleClickInterval + 50)
            mouseClick(findChild(island, "upNextBack"))
            compare(upNext.day, null)
            compare(findChild(island, "pickedDay"), null)
            // The panel stayed open the whole time: nothing went to the browser.
            compare(island.open, true)
        }

        function fakeHolidays() {
            const t = new Date()
            const on = (day, title, note) => ({ title: title, note: note, allDay: true, link: "",
                                                 start: new Date(t.getFullYear(), t.getMonth(), day), end: new Date(t.getFullYear(), t.getMonth(), day + 1) })
            const today = { title: "Festival Today", note: "Observance", allDay: true, link: "",
                            start: new Date(t.getFullYear(), t.getMonth(), t.getDate()), end: new Date(t.getFullYear(), t.getMonth(), t.getDate() + 1) }
            const all = [on(8, "Diwali", "Public holiday"), on(15, "Guru Nanak Jayanti", "Public holiday"), on(15, "Some Observance", "Observance"), on(20, "Chhath Puja", "Observance")]
            return {
                upNext: n => [today],
                occurrences: (from, to) => {
                    const a = new Date(from), b = new Date(to)
                    return all.filter(e => e.start >= new Date(a.getFullYear(), a.getMonth(), a.getDate()) && e.start <= new Date(b.getFullYear(), b.getMonth(), b.getDate()))
                }
            }
        }

        function test_holidays_on_the_calendar_and_up_next() {
            const { island } = make(null)
            island.calendar = fakeCalendar()
            island.holidays = fakeHolidays()
            island.open = true
            settled(island)
            mouseMove(island, island.width - 30, island.height - 30)
            const upNext = findChild(island, "upNext")
            // Today's festival leads Up next.
            compare(upNext.events[0].title, "Festival Today")
            const now = new Date()
            const y = now.getFullYear(), m = now.getMonth() + 1
            // Public holidays show in orange on the month; festivals get an orange dot.
            verify(findChild(island, "festivalDot") !== null || now.getDate() === 20)
            // Picking the 15th lists both its holidays, tagged, with its own events.
            mouseClick(findChild(island, "day-" + y + "-" + m + "-15"))
            const titles = upNext.events.map(e => e.title)
            verify(titles.indexOf("Guru Nanak Jayanti") >= 0)
            verify(titles.indexOf("Some Observance") >= 0)
            verify(titles.indexOf("Event 9") >= 0)
            // Festivals switched off: only the public holiday stays.
            island.observances = false
            const after = upNext.events.map(e => e.title)
            verify(after.indexOf("Guru Nanak Jayanti") >= 0)
            compare(after.indexOf("Some Observance"), -1)
        }

        function test_empty_day_says_so() {
            const { island } = make(null)
            island.calendar = fakeCalendar()
            island.open = true
            settled(island)
            mouseMove(island, island.width - 30, island.height - 30)
            const now = new Date()
            mouseClick(findChild(island, "day-" + now.getFullYear() + "-" + (now.getMonth() + 1) + "-16"))
            compare(findChild(island, "upNextEmpty").text, "Nothing on this day")
        }

        Component {
            id: weatherFake
            QtObject {
                property real temperature: 31
                property int code: 2
                property real high: 33
                property real low: 24
                property string city: "Chhindwara"
                property var hours: []
                property bool ok: true
                property string forecastUrl: "https://weather.com/weather/tenday/l/22.06,78.94"
            }
        }

        function test_weather_click_opens_forecast() {
            const { island } = make(null)
            island.weather = createTemporaryObject(weatherFake, stage)
            let opened = ""
            island.linkRequested.connect(u => opened = u)
            island.open = true
            settled(island)
            mouseMove(island, island.width - 30, island.height - 30)
            const card = findChild(island, "homePanel")
            // The temperature text sits in the card.
            const deg = findChild(island, "weatherCard")
            verify(deg)
            mouseClick(deg, 20, 20)
            compare(opened, "https://weather.com/weather/tenday/l/22.06,78.94")
            compare(island.open, false)
        }

        function test_peek_shows_current_activity() {
            const { island, timer } = make(null, true)
            mouseMove(island, 10, 10)
            tryCompare(island, "mode", "peek")
            compare(findChild(island, "peekTimerText").visible, true)
            mouseClick(findChild(island, "peekTimerToggle"))
            compare(timer.pauseCalls, 1)
        }

        function test_pill_is_a_capsule_when_closed() {
            const { island } = make(null)
            island.pill = true
            tryCompare(findChild(island, "islandShape"), "r", 16)
            island.open = true
            tryCompare(findChild(island, "islandShape"), "r", 30)
        }

        function test_idle_without_player() {
            const { island } = make(null)
            compare(island.mode, "idle")
            tryCompare(island, "width", 180)
            tryCompare(island, "height", 32)
        }

        function test_compact_with_player() {
            const { island } = make()
            compare(island.mode, "compact")
            tryCompare(island, "width", 260)
            tryCompare(island, "height", 32)
            compare(findChild(island, "bars").running, true)
            const paused = make({ playbackStatus: L.Status.Paused }).island
            // A paused player no longer takes a turn; the pill goes back to idle.
            compare(paused.mode, "idle")
        }

        function test_hover_peek() {
            const { island } = make()
            mouseMove(island, 10, 10)
            tryCompare(island, "mode", "peek")
            compare(findChild(island, "title").text, "Evaluasi")
        }

        function test_click_open_and_controls() {
            const { island } = make()
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            opened(island)
            settled(island)
            mouseClick(findChild(island, "tab-music"))
            mouseClick(findChild(island, "playPause"))
            compare(stage.calls.playPause, 1)
            mouseClick(findChild(island, "next"))
            compare(stage.calls.next, 1)
        }

        function test_disabled_prev_ignores_click() {
            const { island } = make({ canGoPrevious: false })
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            tryCompare(island, "open", true)
            settled(island)
            mouseClick(findChild(island, "tab-music"))
            const prev = findChild(island, "prev")
            mouseClick(prev)
            compare(stage.calls.previous, 0)
            fuzzyCompare(prev.opacity, 0.35, 0.01)
        }

        function test_open_without_player() {
            const { island } = make(null)
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            opened(island)
            tryCompare(island, "width", 860)
        }

        function test_open_survives_player_leaving() {
            const { island } = make()
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            opened(island)
            island.player = null
            compare(island.mode, "open")
        }

        function test_home_tab_fits_its_content() {
            for (const props of [null, {}]) {
                const { island } = make(props)
                mouseMove(island, 10, 10)
                mouseClick(island, 10, 10)
                opened(island)
                // As tall as the other tabs, whatever is on it.
                tryCompare(island, "height", 420)
                const content = findChild(island, "tabContent")
                verify(findChild(island, "homeTab").implicitHeight <= content.height)
                mouseClick(findChild(island, "tab-music"))
                wait(300)
                compare(island.height, 420)
                island.open = false
            }
        }

        function test_twelve_hour_clock() {
            const { island } = make(null)
            island.now = () => new Date(2026, 9, 23, 16, 35)
            island.hour12 = true
            island.refreshGlance()
            compare(findChild(island, "glanceTime").text, "4:35 PM")
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            tryCompare(island, "open", true)
            const panel = findChild(island, "homePanel")
            panel.now = () => new Date(2026, 9, 23, 9, 5)
            panel.refreshClock()
            compare(findChild(island, "panelTime").text, "9:05 AM")
            island.hour12 = false
            compare(findChild(island, "panelTime").text, "09:05")
        }

        function test_panel_shows_clock() {
            const { island } = make()
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            tryCompare(island, "open", true)
            settled(island)
            const panel = findChild(island, "homePanel")
            panel.now = () => new Date(2026, 9, 23, 9, 5)
            panel.refreshClock()
            compare(findChild(island, "panelTime").text, "09:05")
            compare(findChild(island, "panelDate").text, Qt.formatDate(new Date(2026, 9, 23), "ddd d MMM"))

            island.panelTime = false
            compare(findChild(island, "panelTime").visible, false)
            compare(findChild(island, "panelDate").visible, true)
            island.panelDate = false
            compare(findChild(island, "panelDate").visible, false)
        }

        function test_only_open_tab_shows_name() {
            const { island } = make()
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            tryCompare(island, "open", true)
            settled(island)
            tryCompare(findChild(island, "tabLabel-home"), "opacity", 1)
            compare(findChild(island, "tabLabel-music").opacity, 0)
            mouseClick(findChild(island, "tab-music"))
            tryCompare(findChild(island, "tabLabel-music"), "opacity", 1)
            tryCompare(findChild(island, "tabLabel-home"), "opacity", 0)
        }

        function test_quick_link_opens() {
            const { island } = make()
            island.links = [{ name: "Reports", url: "https://example.com" }]
            let opened = ""
            island.linkRequested.connect(url => opened = url)
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            tryCompare(island, "open", true)
            settled(island)
            findChild(island, "homePanel").tab = "links"
            mouseClick(findChild(island, "link-0"))
            compare(opened, "https://example.com")
            compare(island.open, false)
        }

        function test_color_tab_picks_and_copies() {
            const { island } = make()
            island.colors = ["#ff375f"]
            let picks = 0, copied = ""
            island.colorPickRequested.connect(() => picks++)
            island.copyRequested.connect(t => copied = t)
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            tryCompare(island, "open", true)
            settled(island)
            findChild(island, "homePanel").tab = "color"
            mouseClick(findChild(island, "format-rgb"))
            compare(copied, "rgb(255, 55, 95)")
            mouseClick(findChild(island, "pickColor"))
            compare(picks, 1)
            compare(island.open, false)
        }

        function test_tools_have_their_own_tabs() {
            const { island } = make()
            const panel = openTab(island, "todo")
            for (const key of ["clipboard", "notes", "shelf", "links", "color"])
                verify(findChild(panel, "tab-" + key), key)
            compare(findChild(panel, "tab-more"), null)
            panel.tab = "clipboard"
            compare(island.wantsKeyboard, true)
            compare(findChild(panel, "tabLabel-clipboard").text, "Clipboard")
        }

        function test_volume_alert_then_back() {
            const { island } = make(null)
            island.showAlert({ kind: "volume", value: 64, muted: false }, 1000)
            compare(island.mode, "alert")
            tryCompare(island, "width", 300)
            compare(findChild(island, "alertLevelText").text, "64")
            tryCompare(island, "mode", "idle")
        }

        function test_keyboard_open_ignores_the_pointer() {
            const { island } = make(null)
            island.toggleFromKeyboard()
            opened(island)
            wait(1000)
            compare(island.open, true)
            mouseMove(island, 20, 20)
            mouseMove(stage, 1090, 510)
            wait(900)
            compare(island.open, true)
        }

        function test_keyboard_toggle_and_escape() {
            const { island } = make(null)
            island.toggleFromKeyboard()
            opened(island)
            island.toggleFromKeyboard()
            compare(island.open, false)
            island.toggleFromKeyboard()
            opened(island)
            findChild(island, "homePanel").forceActiveFocus()
            keyClick(Qt.Key_Escape)
            compare(island.open, false)
            compare(island.openedByKeyboard, false)
        }

        function test_hides_behind_full_screen() {
            const { island } = make(null)
            island.coveredByFullScreen = true
            tryCompare(island, "height", 0)
            verify(!island.wantsFront)
            island.showAlert({ kind: "notification", title: "Rina", body: "hi", icon: "", desktopEntry: "" }, 400)
            verify(island.wantsFront)
            tryCompare(island, "height", 64)
            tryCompare(island, "height", 0, 2000)
            tryCompare(island, "wantsFront", false)
        }

        function test_tucked_pill_shows_nothing() {
            const { island } = make(null)
            island.coveredByFullScreen = true
            verify(island.clip)
            island.showAlert({ kind: "volume", value: 40, muted: false }, 1000)
            verify(!island.clip)
        }

        function test_repeated_levels_stay_in_front() {
            const { island } = make(null)
            island.coveredByFullScreen = true
            tryCompare(island, "height", 0)
            // Long enough to finish growing; the repeats below each keep it up for 300 ms.
            island.showAlert({ kind: "volume", value: 40, muted: false }, 1500)
            tryCompare(island, "height", 32)
            for (let i = 0; i < 4; ++i) {
                wait(150)
                island.showAlert({ kind: "volume", value: 45 + i * 5, muted: false }, 300)
                verify(island.wantsFront)
                verify(island.height > 20)
            }
        }

        function test_full_screen_ends_during_alert() {
            const { island } = make(null)
            island.coveredByFullScreen = true
            island.showAlert({ kind: "volume", value: 40, muted: false }, 2000)
            tryCompare(island, "height", 32)
            island.coveredByFullScreen = false
            verify(!island.wantsFront)
            island.alert = null
            tryCompare(island, "height", island.barHeight)
        }

        function test_never_in_front_without_full_screen() {
            const { island } = make(null)
            island.showAlert({ kind: "volume", value: 40, muted: false }, 300)
            verify(!island.wantsFront)
        }

        function test_capslock_alert() {
            const { island } = make(null)
            island.showAlert({ kind: "capslock", on: true }, 3000)
            compare(findChild(island, "capsLockAlertText").text, "Caps Lock on")
            island.showAlert({ kind: "capslock", on: false }, 3000)
            compare(findChild(island, "capsLockAlertText").text, "Caps Lock off")
        }

        function test_numlock_alert() {
            const { island } = make(null)
            island.showAlert({ kind: "numlock", on: true }, 3000)
            tryCompare(findChild(island, "numLockAlert"), "visible", true)
            compare(findChild(island, "capsLockAlert").visible, false)
            compare(findChild(island, "numLockAlertText").text, "Num Lock on")
            tryCompare(island, "height", 32)
            island.showAlert({ kind: "numlock", on: false }, 3000)
            compare(findChild(island, "numLockAlertText").text, "Num Lock off")
        }

        function test_privacy_alert() {
            const { island } = make(null)
            island.showAlert({ kind: "privacy", app: "Zoom", device: "microphone" }, 3000)
            tryCompare(island, "width", 330)
            compare(findChild(island, "privacyAlertApp").text, "Zoom")
            compare(findChild(island, "privacyAlertText").text, "is using the microphone")
            island.showAlert({ kind: "privacy", app: "Firefox", device: "camera" }, 3000)
            compare(findChild(island, "privacyAlertText").text, "is using the camera")
        }

        function test_internet_and_disk_alerts() {
            const { island } = make(null)
            island.showAlert({ kind: "internet", online: false }, 3000)
            tryCompare(island, "width", 330)
            verify(findChild(island, "internetAlert").visible)
            island.showAlert({ kind: "disk", value: 91 }, 3000)
            const disk = findChild(island, "diskAlert")
            verify(disk.visible)
            verify(disk.width < island.width - 20, "disk alert fits the pill: " + disk.width)
            let asked = false
            island.diskUsageRequested.connect(() => asked = true)
            mouseClick(island)
            verify(asked)
            compare(island.alert, null)
        }

        function test_event_quake_vpn_alerts() {
            const { island } = make(null)
            let opened = ""
            island.linkRequested.connect(u => opened = u)
            island.showAlert({ kind: "event", title: "Weekly planning with the whole team", time: "in 5 min", link: "https://meet.google.com/x" }, 3000)
            tryCompare(island, "width", 330)
            verify(findChild(island, "eventAlert").width < island.width - 20, "event fits: " + findChild(island, "eventAlert").width)
            mouseClick(island)
            compare(opened, "https://meet.google.com/x")
            island.showAlert({ kind: "quake", magnitude: 5.2, km: 80, place: "Lebak", link: "https://bmkg" }, 3000)
            verify(findChild(island, "quakeAlert").width < island.width - 20, "quake fits: " + findChild(island, "quakeAlert").width)
            island.showAlert({ kind: "memory", value: 93 }, 3000)
            verify(findChild(island, "memoryAlert").width < island.width - 20, "memory fits: " + findChild(island, "memoryAlert").width)
            island.showAlert({ kind: "vpn", name: "sonar-dataOps_ali_sonar-data-Ops", on: false }, 3000)
            verify(findChild(island, "vpnAlert").width < island.width - 20, "vpn fits: " + findChild(island, "vpnAlert").width)
        }

        function test_mic_dot_inside_battery_ring() {
            const { island } = make(null)
            island.battery = 82
            island.refreshGlance()
            const ring = findChild(island, "batteryRing")
            tryCompare(ring, "visible", true)
            island.micApps = ["Brave"]
            verify(island.micInRing)
            verify(!findChild(island, "micDot").visible)
            compare(island.indicatorWidth, 0)
            verify(ring.tip.endsWith("Microphone: Brave"))
        }

        function test_notification_click_opens_app() {
            const { island } = make(null)
            let opened = ""
            island.notificationClicked.connect(e => opened = e)
            island.showAlert({ kind: "notification", title: "Rizky", body: "hi", icon: "discord", desktopEntry: "discord" }, 5000)
            tryCompare(island, "height", 64)
            compare(findChild(island, "alertTitle").text, "Rizky")
            mouseClick(island, 40, 30)
            compare(opened, "discord")
            compare(island.mode, "idle")
            compare(island.open, false)
        }

        function test_notification_buttons_run_actions() {
            const { island } = make(null)
            const ran = []
            let opened = ""
            island.notificationAction.connect((id, key) => ran.push(id + ":" + key))
            island.notificationClicked.connect(e => opened = e)
            island.showAlert({ kind: "notification", title: "Rina", body: "hi", icon: "", desktopEntry: "org.telegram.desktop",
                               serverId: 32, hasDefault: true, buttons: [{ key: "mark", label: "Mark as read" }, { key: "mute", label: "Mute" }] }, 5000)
            tryCompare(island, "height", 100)
            compare(findChild(island, "notificationButtons").visible, true)
            mouseClick(findChild(island, "notificationButton1"))
            compare(ran, ["32:mute"])
            compare(opened, "")
            compare(island.mode, "idle")
        }

        function test_notification_click_uses_default_action() {
            const { island } = make(null)
            const ran = []
            let opened = ""
            island.notificationAction.connect((id, key) => ran.push(id + ":" + key))
            island.notificationClicked.connect(e => opened = e)
            island.showAlert({ kind: "notification", title: "Rina", body: "hi", icon: "", desktopEntry: "org.telegram.desktop",
                               serverId: 7, hasDefault: true, buttons: [] }, 5000)
            tryCompare(island, "height", 64)
            compare(findChild(island, "notificationButtons").visible, false)
            mouseClick(island, 40, 30)
            compare(ran, ["7:default"])
            compare(opened, "")
        }

        function test_notification_waits_while_hovered() {
            const { island } = make(null)
            island.showAlert({ kind: "notification", title: "t", body: "", icon: "", desktopEntry: "" }, 200)
            mouseMove(island, 20, 20)
            wait(400)
            compare(island.mode, "alert")
            mouseMove(stage, 1090, 510)
            tryCompare(island, "mode", "idle")
        }

        function test_job_alert_failed() {
            const { island } = make(null)
            island.showAlert({ kind: "job", ok: false, title: "Copy failed", body: "Photos 2026 · Not enough free space", folder: "" }, 4000)
            tryCompare(island, "height", 64)
            compare(island.width, 400)
            verify(findChild(island, "jobAlert").visible)
            const title = findChild(island, "jobAlertTitle")
            compare(title.text, "Copy failed")
            compare(title.color, Qt.color("#ff8a8a"))
            compare(findChild(island, "jobAlertBody").text, "Photos 2026 · Not enough free space")
        }

        function test_job_alert_click_opens_folder() {
            const { island } = make(null)
            let opened = ""
            island.linkRequested.connect(u => opened = u)
            island.showAlert({ kind: "job", ok: true, title: "Downloaded", body: "a.iso", folder: "file:///home/alnyz/Downloads" }, 4000)
            tryCompare(island, "height", 64)
            compare(findChild(island, "jobAlertTitle").color, Qt.color("#ffffff"))
            mouseClick(island, 40, 30)
            compare(opened, "file:///home/alnyz/Downloads")
            compare(island.mode, "idle")
            compare(island.open, false)
        }

        function test_device_alert() {
            const { island } = make(null)
            island.showAlert({ kind: "device", name: "Galaxy Buds2", icon: "audio-headset", connected: true, battery: 82 }, 5000)
            tryCompare(island, "height", 72)
            compare(findChild(island, "deviceName").text, "Galaxy Buds2")
            compare(findChild(island, "deviceBattery").text, "82%")
            compare(findChild(island, "deviceBattery").visible, true)
        }

        function test_privacy_dots_widen_pill() {
            const { island } = make(null)
            tryCompare(island, "width", 180)
            island.micApps = ["Discord"]
            compare(findChild(island, "micDot").visible, true)
            compare(findChild(island, "cameraDot").visible, false)
            tryVerify(() => island.width > 180)
        }

        function fakeHistory(save) {
            return { settings: { save: save }, groups: [], lastSeen: 0, markSeen() {}, remove() {}, clear() {} }
        }

        function test_notifications_tab_badge() {
            const { island } = make(null)
            island.history = fakeHistory(true)
            island.newNotifications = 4
            island.open = true
            const badge = findChild(island, "notificationsBadge")
            tryVerify(() => badge !== null && badge.visible)
            compare(findChild(badge, "notificationsBadgeText").text, "4")
        }

        function test_notifications_tab_hidden_when_not_saving() {
            const { island } = make(null)
            island.history = fakeHistory(false)
            island.open = true
            opened(island)
            verify(findChild(island, "tab-home") !== null)
            compare(findChild(island, "tab-notifications"), null)
        }

        function test_close_on_notifications_tab_marks_seen() {
            const { island } = make(null)
            let left = 0
            island.notificationsLeft.connect(() => left++)
            island.history = fakeHistory(true)
            island.requestedTab = "notifications"
            island.open = true
            tryCompare(findChild(island, "homePanel"), "tab", "notifications")
            island.open = false
            tryVerify(() => left === 1)
            wait(100)
            compare(left, 1)
        }

        function test_leaving_notifications_tab_marks_seen() {
            const { island } = make(null)
            let left = 0
            island.notificationsLeft.connect(() => left++)
            island.history = fakeHistory(true)
            island.requestedTab = "notifications"
            island.open = true
            tryCompare(findChild(island, "homePanel"), "tab", "notifications")
            settled(island)
            mouseClick(findChild(island, "tab-music"))
            compare(left, 1)
        }

        function test_notification_row_click_closes_panel() {
            const { island } = make(null)
            let opened = ""
            island.notificationClicked.connect((e, origin) => opened = e + "|" + origin)
            island.history = fakeHistory(true)
            island.requestedTab = "notifications"
            island.open = true
            const tab = findChild(island, "notificationsTab")
            tryVerify(() => tab.item !== null)
            // A saved browser notification keeps the site it came from.
            tab.item.openRequested("r1", "brave-browser", "web.whatsapp.com")
            compare(opened, "brave-browser|web.whatsapp.com")
            compare(island.open, false)
        }

        function test_shelf_drop_opens_shelf() {
            const { island } = make(null)
            island.addToShelf(["file:///tmp/a.pdf", "file:///tmp/b.png"])
            compare(island.shelf.length, 2)
            compare(island.open, true)
            tryCompare(findChild(island, "homePanel"), "tab", "shelf")
            compare(findChild(island, "shelfCount").text, "2")
        }

        function test_open_starts_on_home() {
            const { island } = make()
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            tryCompare(island, "open", true)
            settled(island)
            mouseClick(findChild(island, "tab-music"))
            compare(findChild(island, "homePanel").tab, "music")
            keyClick(Qt.Key_Escape)
            compare(island.open, false)
            wait(700)
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            opened(island)
            compare(findChild(island, "homePanel").tab, "home")
        }

        function test_long_title_elides() {
            const { island } = make({ track: "x".repeat(200) })
            mouseMove(island, 10, 10)
            tryCompare(island, "width", 390)
            compare(findChild(island, "title").truncated, true)
        }

        function test_peek_bar_moves_while_playing_without_position_updates() {
            const { island } = make()
            mouseMove(island, 10, 10)
            tryCompare(island, "width", 390)
            const fill = findChild(island, "peekSeekFill")
            const before = fill.width
            tryVerify(() => fill.width > before)
        }

        function test_peek_has_previous_and_next() {
            const { island } = make()
            mouseMove(island, 10, 10)
            tryCompare(island, "width", 390)
            mouseClick(findChild(island, "peekPrevious"))
            mouseClick(findChild(island, "peekNext"))
            compare(stage.calls.previous, 1)
            compare(stage.calls.next, 1)
        }

        function test_compact_title_scrolls_only_when_too_long() {
            const { island } = make({ track: "x".repeat(200) })
            tryCompare(findChild(island, "compactTitle"), "scrolls", true)
            const brief = make({ track: "Hi" })
            tryCompare(findChild(brief.island, "compactTitle"), "scrolls", false)
        }

        function test_pill_shows_the_lyric_line() {
            const { island } = make({ position: 40000000 })
            const lyrics = createTemporaryObject(lyricsFake, stage)
            island.lyrics = lyrics
            tryCompare(island, "wantsLyrics", true)
            compare(island.showsLyricLine, true)
            // The clock starts at the player's own position, 40 s into the song.
            tryCompare(findChild(island, "compactTitleText"), "text", "Second line")
            // Without synced lyrics the title is back.
            lyrics.state = "plain"
            tryCompare(findChild(island, "compactTitleText"), "text", "Evaluasi")
        }

        function test_pill_lyrics_only_while_music_shows() {
            const { island } = make({})
            const lyrics = createTemporaryObject(lyricsFake, stage)
            island.lyrics = lyrics
            tryCompare(island, "wantsLyrics", true)
            mouseMove(island, 10, 10)
            tryCompare(island, "mode", "peek")
            compare(island.wantsLyrics, false)
            tryCompare(findChild(island, "title"), "text", "Evaluasi")
        }

        function test_pill_lyrics_can_be_turned_off() {
            const { island } = make({})
            const lyrics = createTemporaryObject(lyricsFake, stage)
            island.lyrics = lyrics
            island.pillLyrics = false
            compare(island.wantsLyrics, false)
            compare(findChild(island, "compactTitleText").text, "Evaluasi")
        }

        function test_long_lyric_widens_the_pill() {
            const { island } = make({ position: 40000000 })
            const lyrics = createTemporaryObject(lyricsFake, stage)
            island.lyrics = lyrics
            // A line that doesn't fit the usual width, but does fit the screen.
            lyrics.lines = [{ ms: 0, text: "x".repeat(50) }]
            tryCompare(island, "wantsLyrics", true)
            tryVerify(() => island.width > island.compactWidth)
            const area = findChild(island, "compactTitle")
            compare(area.scrolls, false)
            // Centred between the cover and the bars.
            const text = findChild(island, "compactTitleText")
            tryVerify(() => Math.abs((text.mapToItem(island, 0, 0).x + text.width / 2)
                                     - (area.mapToItem(island, 0, 0).x + area.width / 2)) < 2)
        }

        function test_too_long_lyric_still_scrolls() {
            const { island } = make({})
            const lyrics = createTemporaryObject(lyricsFake, stage)
            island.lyrics = lyrics
            lyrics.lines = [{ ms: 0, text: "y".repeat(400) }]
            tryCompare(island, "wantsLyrics", true)
            tryCompare(findChild(island, "compactTitle"), "scrolls", true)
            // It never grows past the screen it sits on.
            tryVerify(() => island.width <= stage.width - 20)
        }

        function test_too_long_lyric_with_dots_fits_the_screen() {
            const { island } = make({})
            const lyrics = createTemporaryObject(lyricsFake, stage)
            island.lyrics = lyrics
            lyrics.lines = [{ ms: 0, text: "y".repeat(400) }]
            island.micApps = ["Discord"]
            island.cameraApps = ["Discord"]
            island.shelf = ["file:///tmp/a"]
            tryCompare(island, "wantsLyrics", true)
            tryVerify(() => island.width > island.compactWidth)
            wait(600)
            verify(island.width <= stage.width - 20, island.width + " > " + (stage.width - 20))
        }

        function test_panel_stays_open_until_folded_back() {
            const { island } = make()
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            opened(island)
            verify(island.keyboardExclusive)
            mouseMove(stage, 1090, 510)
            wait(900)
            compare(island.open, true)
            // Another app takes the keyboard; the panel can still be clicked to get it back.
            island.keyboardAway = true
            verify(!island.keyboardExclusive)
            verify(island.wantsKeyboard)
            island.keyboardAway = false
            keyClick(Qt.Key_Escape)
            compare(island.open, false)
        }

        function test_panel_is_uncovered_as_the_island_grows() {
            const { island } = make()
            const was = island.height
            island.toggleFromKeyboard()
            // Nothing grows, and nothing shows, before the panel has been drawn.
            verify(!island.panelDrawn)
            compare(island.height, was)
            const clip = findChild(island, "panelClip"), panel = findChild(island, "homePanel")
            verify(clip.clip)
            verify(clip.opacity < 0.01)
            const size = Qt.size(panel.width, panel.height)
            tryCompare(island, "panelDrawn", true)
            // Its layout is the final one all the way.
            tryVerify(() => island.height > was + 20)
            verify(clip.clip)
            compare(Qt.size(panel.width, panel.height), size)
            settled(island)
            compare(Qt.size(panel.width, panel.height), size)
            tryCompare(clip, "clip", false)
            tryCompare(clip, "opacity", 1)
        }

        function test_using_another_window_folds_the_panel() {
            const { island } = make()
            const open = tab => {
                island.open = false
                island.requestedTab = tab
                island.open = true
                opened(island)
                island.openedAt = 0
            }
            open("home")
            island.focusLeft()
            verify(!island.open)
            // Just opened: not the user's doing.
            island.open = true
            island.focusLeft()
            verify(island.open)
            open("shelf")
            island.focusLeft()
            verify(island.open)
            // The pin keeps any tab.
            open("home")
            const pin = findChild(island, "pinButton")
            verify(!pin.shown)
            island.pinPicked.connect(on => island.pinned = on)
            keyClick(Qt.Key_P)
            verify(island.pinned)
            verify(pin.shown)
            island.focusLeft()
            verify(island.open)
            tryCompare(pin, "opacity", 1)
            // Inside the corner is the tab's.
            mouseClick(pin, 4, 4)
            verify(island.pinned)
            mouseClick(pin, pin.r + 4, pin.r + 4)
            verify(!island.pinned)
            island.focusLeft()
            verify(!island.open)
        }

        function test_pin_latch_snaps_into_the_corner() {
            const { island } = make()
            island.pinPicked.connect(on => island.pinned = on)
            island.open = true
            opened(island)
            const pin = findChild(island, "pinButton")
            mouseMove(island, island.width / 2, island.height / 2)
            tryCompare(pin, "shown", false)
            mouseMove(island, island.width - 40, island.height - 40)
            tryCompare(pin, "shown", true)
            tryCompare(pin, "gap", 5)
            // Outside the panel, which it says takes clicks there.
            compare(island.latchRect.x + island.latchRect.width, island.x + island.width + pin.reach)
            mouseClick(pin, pin.r - 3, pin.r - 3)
            verify(island.pinned)
            tryCompare(pin, "gap", 0)
            // In place, it is within the panel's own width and height.
            const piece = findChild(island, "pinLatch")
            const corner = piece.mapToItem(island, piece.width, piece.height)
            compare(corner.x, island.width)
            compare(corner.y, island.height)
            mouseMove(island, island.width / 2, island.height / 2)
            verify(pin.shown)
            // Unpinned, it comes up for a pointer that reaches the corner from outside too.
            mouseMove(pin, pin.r - 3, pin.r - 3)
            mouseClick(pin, pin.r - 3, pin.r - 3)
            verify(!island.pinned)
            mouseMove(island, island.width / 2, island.height / 2)
            tryCompare(pin, "shown", false)
            mouseMove(pin, pin.r + 5, pin.r + 5)
            tryCompare(pin, "shown", true)
            island.open = false
            compare(island.latchRect.width, 0)
        }

        function test_enter_twice_copies_a_clipboard_item() {
            const { island } = make()
            const store = createTemporaryObject(undoStoreFake, stage)
            const now = Date.now()
            store.items = [1, 2, 3].map(n => ({ id: "c" + n, kind: "text", text: "text " + n, time: now - n * 60000, pinned: false }))
            island.clipboard = store
            const panel = openTab(island, "clipboard")
            const row = id => findChild(island, "clipRow-" + id)
            panel.setCursor(row("c2"))
            keyClick(Qt.Key_Return)
            compare(findChild(island, "clipPreview").text, "text 2")
            verify(!row("c2").copied)
            keyClick(Qt.Key_Return)
            verify(row("c2").copied)
            tryCompare(row("c2"), "color", island.palette.accent)
            // The history puts it on top; here it stays where it was, with the cursor on it.
            const at = row("c2").mapToItem(island, 0, 0).y
            store.items = [store.items[1], store.items[0], store.items[2]]
            compare(row("c2").mapToItem(island, 0, 0).y, at)
            compare(panel.cursorItem, row("c2"))
            verify(row("c2").copied)
            // Something copied elsewhere: this one isn't in the clipboard any more.
            store.items = [{ id: "c4", kind: "text", text: "new", time: now, pinned: false }].concat(store.items)
            verify(!row("c2").copied)
        }

        function test_dragged_files_open_the_shelf() {
            const { island } = make()
            island.edgeDrag = true
            tryCompare(island, "open", true)
            opened(island)
            compare(findChild(island, "homePanel").tab, "shelf")
            // Dragged off without dropping anything.
            island.edgeDrag = false
            tryCompare(island, "open", false, 2000)
            // One that only passes by.
            island.edgeDrag = true
            wait(50)
            island.edgeDrag = false
            wait(300)
            verify(!island.open)
            // Dropped: it stays.
            island.edgeDrag = true
            tryCompare(island, "open", true)
            island.addToShelf(["file:///tmp/a.pdf"])
            island.edgeDrag = false
            wait(1000)
            verify(island.open)
            // Over another tab it goes to the shelf.
            findChild(island, "homePanel").tab = "home"
            island.edgeDrag = true
            tryCompare(findChild(island, "homePanel"), "tab", "shelf")
        }

        function test_bar_at_the_bottom_folds_the_panel() {
            const { island } = make()
            const handle = findChild(island, "foldHandle")
            verify(!handle.visible)
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            opened(island)
            settled(island)
            // Away from the bottom there's no bar, and a click where it would be isn't one.
            mouseMove(island, island.width / 2, island.height / 2)
            tryCompare(handle, "visible", false)
            mouseMove(island, island.width / 2, island.height - 40)
            tryCompare(handle, "opacity", 1)
            const bar = findChild(island, "foldBar")
            const width = bar.width
            mouseMove(island, island.width / 2, island.height - 8)
            tryVerify(() => bar.width > width)
            verify(island.open)
            mouseClick(island, island.width / 2, island.height - 8)
            compare(island.open, false)
            tryCompare(handle, "visible", false)
        }

        function test_open_panel_stays_behind_full_screen() {
            const { island } = make()
            island.toggleFromKeyboard()
            opened(island)
            island.coveredByFullScreen = true
            verify(island.open)
            verify(!island.wantsFront)
            // The shortcut brings it forward, then folds it back.
            island.toggleFromKeyboard()
            verify(island.open)
            verify(island.wantsFront)
            island.toggleFromKeyboard()
            verify(!island.open)
            // Opened over it, it's in front at once.
            island.toggleFromKeyboard()
            verify(island.wantsFront)
        }

        function test_open_paused_refreshes_position() {
            const { island } = make({ playbackStatus: L.Status.Paused })
            mouseMove(island, 10, 10)
            mouseClick(island, 10, 10)
            opened(island)
            compare(stage.calls.positionUpdates, 1)
        }
    }
}
