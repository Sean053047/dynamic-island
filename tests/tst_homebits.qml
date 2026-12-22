import QtQuick
import QtTest
import "../qml"

Item {
    id: stage
    width: 400
    height: 400

    Component {
        id: menuComp
        PowerMenu { x: 20; y: 20 }
    }
    Component {
        id: devMenuComp
        DevicesMenu { x: 20; y: 20 }
    }
    Component {
        id: iconComp
        DeviceIcon {}
    }
    Component {
        id: notifComp
        HomeNotifications { width: 200 }
    }

    TestCase {
        name: "PowerMenu"
        when: windowShown

        function test_items_and_choice() {
            const m = createTemporaryObject(menuComp, stage)
            const chosen = []
            m.chosen.connect(k => chosen.push(k))
            m.open()
            tryCompare(m, "opened", true)
            for (const key of ["shutdown", "reboot", "sleep", "logout", "lock"])
                verify(findChild(m.contentItem, "power-" + key), key)
            mouseClick(findChild(m.contentItem, "power-reboot"))
            compare(chosen, ["reboot"])
            tryCompare(m, "visible", false)
        }

        function test_sized_to_its_rows() {
            const m = createTemporaryObject(menuComp, stage)
            verify(!m.visible)
            m.open()
            tryCompare(m, "opened", true)
            compare(m.height, 5 * 34 + 2 * m.padding)
        }
    }

    TestCase {
        name: "Devices"
        when: windowShown

        function test_menu_picks_the_main_one() {
            const list = ["a", "b"].map(n => ({ id: n, name: n, icon: "input-mouse", battery: 50, pods: null }))
            const m = createTemporaryObject(devMenuComp, stage, { devices: list, shownId: "a" })
            let picked = "", details = 0
            m.picked.connect(id => picked = id)
            m.detailsRequested.connect(() => details++)
            m.open()
            tryCompare(m, "opened", true)
            verify(findChild(m.contentItem, "deviceRow0").current)
            mouseClick(findChild(m.contentItem, "deviceRow1"))
            compare(picked, "b")
            mouseClick(findChild(m.contentItem, "deviceDetails"))
            compare(details, 1)
        }

        function test_icon_shows_the_sides_in_use() {
            const s = { level: 50, charging: false, live: true }, none = { level: -1, charging: false, live: false }
            const at = (l, r) => ({ id: "p", icon: "audio-headset", pods: { left: s, right: s, box: s, single: none, leftAt: l, rightAt: r } })
            const i = createTemporaryObject(iconComp, stage, { device: at("ear", "out") })
            verify(findChild(i, "iconLeft").visible && findChild(i, "iconRight").visible)
            i.device = at("ear", "case")
            verify(findChild(i, "iconLeft").visible && !findChild(i, "iconRight").visible)
            i.device = at("case", "out")
            verify(!findChild(i, "iconLeft").visible && findChild(i, "iconRight").visible)
            i.device = at("case", "case")
            verify(findChild(i, "iconCase").visible)
        }
    }

    TestCase {
        name: "HomeNotifications"
        when: windowShown

        function items(n) {
            const out = []
            for (let i = 0; i < n; ++i)
                out.push({ id: "n" + i, app: "App", icon: "", title: "Title " + i, body: "Body", time: 1000 * i, desktopEntry: "app", origin: "" })
            return out
        }

        function test_fits_the_room() {
            const l = createTemporaryObject(notifComp, stage, { items: items(10), now: () => 100000 })
            l.room = l.headerHeight + 3 * l.rowHeight + 10
            compare(l.shown.length, 3)
            verify(l.visible)
            verify(findChild(l, "homeNotif2"))
            compare(findChild(l, "homeNotif3"), null)
            // Never taller than the room it was given.
            verify(l.implicitHeight <= l.room)
        }

        function test_hidden_without_room_or_items() {
            const l = createTemporaryObject(notifComp, stage, { items: [], room: 500 })
            verify(!l.visible)
            l.items = items(2)
            verify(l.visible)
            l.room = 10
            verify(!l.visible)
        }

        function test_click_opens() {
            const l = createTemporaryObject(notifComp, stage, { items: items(2), room: 500, now: () => 100000 })
            const opened = []
            l.openRequested.connect((id, entry) => opened.push(id + "/" + entry))
            mouseClick(findChild(l, "homeNotif1"))
            compare(opened, ["n1/app"])
        }
    }
}
