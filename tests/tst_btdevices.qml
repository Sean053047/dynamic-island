import QtQuick
import QtTest
import "../qml"

Item {
    id: stage
    width: 400
    height: 400

    Component {
        id: comp
        BluetoothDevices { x: 20; y: 20 }
    }
    Component {
        id: wifiComp
        WifiPopup { x: 20; y: 20 }
    }

    TestCase {
        name: "BluetoothDevices"
        when: windowShown

        readonly property var paired: [
            { path: "/org/bluez/hci0/dev_A", name: "Noise Earbuds", icon: "audio-headset", connected: true, battery: 80 },
            { path: "/org/bluez/hci0/dev_B", name: "Toad One", icon: "input-mouse", connected: true, battery: 9 },
            { path: "/org/bluez/hci0/dev_C", name: "AirPods", icon: "audio-headphones", connected: false, battery: -1 }
        ]

        function test_lists_paired_devices() {
            const p = createTemporaryObject(comp, stage, { devices: paired })
            p.open()
            tryCompare(p, "opened", true)
            compare(findChild(p.contentItem, "btBattery0").text, "80%")
            compare(findChild(p.contentItem, "btBattery1").color, Qt.color("#ff6b6b"))
            compare(findChild(p.contentItem, "btBattery2").text, "Connect")
            compare(findChild(p.contentItem, "btNone").visible, false)
        }

        function test_click_connects_or_disconnects() {
            const p = createTemporaryObject(comp, stage, { devices: paired })
            const asked = []
            p.connectRequested.connect(path => asked.push("connect " + path))
            p.disconnectRequested.connect(path => asked.push("disconnect " + path))
            p.open()
            tryCompare(p, "opened", true)
            mouseClick(findChild(p.contentItem, "btDevice2"))
            mouseClick(findChild(p.contentItem, "btDevice0"))
            compare(asked, ["connect /org/bluez/hci0/dev_C", "disconnect /org/bluez/hci0/dev_A"])
        }

        function test_busy_row_says_so_and_others_wait() {
            const p = createTemporaryObject(comp, stage, { devices: paired, busy: "/org/bluez/hci0/dev_C" })
            let asked = 0
            p.connectRequested.connect(() => ++asked)
            p.disconnectRequested.connect(() => ++asked)
            p.open()
            tryCompare(p, "opened", true)
            compare(findChild(p.contentItem, "btBattery2").text, "Connecting…")
            mouseClick(findChild(p.contentItem, "btDevice0"))
            compare(asked, 0)
        }

        function test_off_and_none() {
            const p = createTemporaryObject(comp, stage, { devices: paired, powered: false })
            p.open()
            tryCompare(p, "opened", true)
            verify(findChild(p.contentItem, "btOff").visible)
            verify(findChild(p.contentItem, "btPower").visible)
            compare(findChild(p.contentItem, "btDevice0"), null)
            p.powered = true
            p.devices = []
            verify(findChild(p.contentItem, "btNone").visible)
        }

        function test_stays_open_and_keeps_clicks() {
            // The panel closes it on a click elsewhere; a click on the list itself (here on its
            // padding) neither closes it nor reaches what's underneath.
            const p = createTemporaryObject(comp, stage, { devices: [] })
            p.open()
            tryCompare(p, "opened", true)
            mouseClick(p, 4, 4)
            verify(p.visible)
            p.close()
            verify(!p.visible)
        }
    }

    TestCase {
        name: "WifiPopup"
        when: windowShown

        readonly property var nets: [
            { ssid: "Home", signal: 85, security: "WPA2 WPA3", secure: true, active: true, saved: true },
            { ssid: "Cafe", signal: 60, security: "", secure: false, active: false, saved: false },
            { ssid: "Office", signal: 40, security: "WPA2", secure: true, active: false, saved: true },
            { ssid: "Neighbour", signal: 30, security: "WPA2", secure: true, active: false, saved: false },
            { ssid: "Campus", signal: 20, security: "WPA2 802.1X", secure: true, active: false, saved: false }
        ]

        function open(props) {
            const p = createTemporaryObject(wifiComp, stage, Object.assign({ networks: nets, canJoin: s => s.indexOf("802.1X") < 0 }, props || {}))
            const asked = []
            p.connectRequested.connect((ssid, pw) => asked.push(ssid + "/" + pw))
            p.open()
            tryCompare(p, "opened", true)
            return { p, asked }
        }

        function test_states() {
            const { p } = open()
            compare(findChild(p.contentItem, "wifiState0").text, "Connected")
            compare(findChild(p.contentItem, "wifiState2").text, "Saved")
            compare(findChild(p.contentItem, "wifiState1").text, "")
        }

        function test_saved_and_open_connect_without_password() {
            const { p, asked } = open()
            mouseClick(findChild(p.contentItem, "wifiNetwork1"))
            mouseClick(findChild(p.contentItem, "wifiNetwork2"))
            // The connected one does nothing.
            mouseClick(findChild(p.contentItem, "wifiNetwork0"))
            compare(asked, ["Cafe/", "Office/"])
            verify(!p.wantsKeyboard)
        }

        function test_new_secured_asks_for_password() {
            const { p, asked } = open()
            mouseClick(findChild(p.contentItem, "wifiNetwork3"))
            compare(p.asking, "Neighbour")
            verify(p.wantsKeyboard)
            const field = findChild(p.contentItem, "wifiPassword3")
            tryVerify(() => field.visible && field.activeFocus)
            keyClick("s"); keyClick("e"); keyClick("c")
            keyClick(Qt.Key_Return)
            compare(asked, ["Neighbour/sec"])
            compare(p.asking, "")
            verify(!p.wantsKeyboard)
        }

        function test_enterprise_goes_to_settings() {
            const { p, asked } = open()
            mouseClick(findChild(p.contentItem, "wifiNetwork4"))
            compare(asked, [])
            verify(findChild(p.contentItem, "wifiMessage").visible)
        }

        function test_off() {
            const { p } = open({ powered: false })
            verify(findChild(p.contentItem, "wifiOff").visible)
            verify(findChild(p.contentItem, "wifiPower").visible)
            verify(!findChild(p.contentItem, "wifiList").visible)
        }
    }
}
