import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami
import Island
import "logic.js" as L

Item {
    id: quick

    readonly property real spacing: 6
    height: 30
    // The user's order (see L.BUTTON_KEYS), and whether the panel is being rearranged: then the
    // buttons are dragged instead of clicked. Holding one down asks for that.
    property alias order: row.order
    property bool arranging: false
    signal arrangeRequested()
    signal arranged(var order)
    // One place left or right, for the keyboard.
    function move(key, dir) { row.step(key, dir) }

    Arranger {
        id: row
        order: L.BUTTON_KEYS
        slots: () => {
            let x = 0
            return quick.shownButtons().map(b => {
                const slot = { key: b.key, x: x, w: b.width }
                x += b.width + quick.spacing
                return slot
            })
        }
        onShownChanged: quick.place()
        onLeftChanged: quick.place()
        onDraggingChanged: quick.place()
        onDropped: order => quick.arranged(order)
    }
    function shownButtons() {
        const byKey = {}
        for (const b of children)
            if (b.key)
                byKey[b.key] = b
        return row.shown.map(k => byKey[k]).filter(b => b && b.shown)
    }
    function place() {
        const slots = row.slots()
        shownButtons().forEach((b, i) => b.x = row.dragging === b.key ? row.left : slots[i].x)
        const last = slots[slots.length - 1]
        width = last ? last.x + last.w : 0
    }
    Component.onCompleted: place()

    // A button's mouse: clicks, or while rearranging, the drag.
    component Grip: MouseArea {
        id: grip
        readonly property Item button: parent
        function at(mouse) { return mapToItem(quick, mouse.x, mouse.y).x }
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: !quick.arranging ? Qt.ArrowCursor : pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        onPressed: mouse => {
            if (quick.arranging && mouse.button === Qt.LeftButton)
                row.begin(button.key, at(mouse), button.x)
        }
        onPressAndHold: mouse => {
            if (quick.arranging || mouse.button !== Qt.LeftButton)
                return
            quick.arrangeRequested()
            row.begin(button.key, at(mouse), button.x)
        }
        onPositionChanged: mouse => row.follow(at(mouse))
        onReleased: row.end()
        onCanceled: row.end()
    }
    // objectName suffixes ("volume", "wifi", ...) of buttons to leave out.
    property var hidden: []
    // Connected Bluetooth devices: the emptiest battery shows as a badge on the Bluetooth button.
    property var devices: []
    readonly property var btSummary: L.bluetoothSummary(devices.filter(d => d.bluetooth))
    // The one the device button shows: the user's pick (its id) while it's connected.
    property string mainId: ""
    readonly property var mainDevice: L.mainDevice(devices, mainId)
    signal mainPicked(string id)
    // A tab the panel should switch to (the volume button opens the mixer).
    signal tabRequested(string tab)
    // The Wi-Fi list's password field takes the keyboard while it's open.
    readonly property bool wantsKeyboard: wifiPopup.wantsKeyboard
    readonly property bool typing: wifiPopup.typing
    readonly property bool menuShown: openMenu !== null
    readonly property Item openMenu: wifiPopup.visible ? wifiPopup : btPopup.visible ? btPopup : devicesMenu.visible ? devicesMenu : null
    // The height the lists may take below the buttons without leaving the island.
    property real menuRoom: 360
    function closeMenus() {
        wifiPopup.close()
        btPopup.close()
        devicesMenu.close()
    }

    // The lists behind the two popups, made only while one is open.
    Loader {
        id: btLoader
        active: btPopup.visible
        sourceComponent: BluetoothWatcher {
            onActionFailed: message => btPopup.message = message
        }
    }
    Loader {
        id: wifiLoader
        active: wifiPopup.visible
        sourceComponent: WifiNetworks {
            onFinished: (ok, message) => wifiPopup.message = ok ? "" : message
        }
    }

    Rectangle {
        id: batteryButton
        readonly property string key: "battery"
        readonly property bool shown: SystemStatus.battery >= 0 && !quick.hidden.includes("battery")
        objectName: "qb-battery"
        visible: shown
        onShownChanged: quick.place()
        onWidthChanged: quick.place()
        z: row.dragging === key ? 5 : 0
        Behavior on x {
            enabled: row.dragging !== "" && row.dragging !== batteryButton.key
            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
        }
        anchors.verticalCenter: parent.verticalCenter
        width: battRow.implicitWidth + 24
        height: 30
        radius: 15
        color: palette.base
        border.color: palette.mid
        border.width: quick.arranging ? 1 : 0

        // Nothing to click, so the keyboard passes it by.
        Grip { readonly property bool keySkip: true }
        Row {
            id: battRow
            anchors.centerIn: parent
            spacing: 6
            Kirigami.Icon {
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16
                readonly property int level: Math.round(SystemStatus.battery / 20) * 20
                source: "battery-" + String(level).padStart(3, "0") + (SystemStatus.charging ? "-charging" : "")
                color: palette.windowText
                isMask: true
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: SystemStatus.battery + "%"
                color: palette.windowText
                font.pixelSize: 12
            }
        }
    }

    // The battery of one device. A click shows them all on the Devices tab.
    QuickButton {
        id: deviceButton
        objectName: "qb-device"
        wanted: quick.mainDevice !== null
        width: deviceFace.implicitWidth + 22
        onWidthChanged: quick.place()
        label: quick.mainDevice ? quick.mainDevice.name + (quick.devices.length > 1 ? " (right-click for the others)" : "") : ""
        onClicked: quick.tabRequested("devices")
        onRightClicked: {
            const show = !devicesMenu.visible
            quick.closeMenus()
            if (show)
                devicesMenu.open()
        }
        Row {
            id: deviceFace
            anchors.centerIn: parent
            spacing: 6
            DeviceIcon {
                objectName: "deviceButtonIcon"
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16
                device: quick.mainDevice
            }
            Text {
                objectName: "deviceButtonText"
                anchors.verticalCenter: parent.verticalCenter
                text: quick.mainDevice && quick.mainDevice.battery >= 0 ? quick.mainDevice.battery + "%" : "–"
                color: L.levelColor(quick.mainDevice ? quick.mainDevice.battery : -1, palette.windowText)
                font.pixelSize: 12
                font.features: { "tnum": 1 }
            }
        }
        DevicesMenu {
            id: devicesMenu
            objectName: "devicesMenu"
            y: parent.height + 8
            x: parent.width - width
            devices: quick.devices
            shownId: quick.mainDevice ? quick.mainDevice.id : ""
            onPicked: id => {
                close()
                quick.mainPicked(id)
            }
            onDetailsRequested: {
                close()
                quick.tabRequested("devices")
            }
        }
    }

    QuickButton {
        objectName: "qb-volume"
        label: "Sound mixer · " + (SystemStatus.muted ? "muted" : SystemStatus.volume + "%") + " (scroll to change, right-click to " + (SystemStatus.muted ? "unmute" : "mute") + ")"
        iconName: SystemStatus.muted ? "audio-volume-muted" : "audio-volume-high"
        onClicked: quick.tabRequested("mixer")
        onRightClicked: SystemStatus.toggleMute()
        property int wheelAccum: 0
        onScrolled: delta => {
            const r = L.wheelSteps(wheelAccum, delta)
            wheelAccum = r.accum
            if (r.steps !== 0)
                SystemStatus.changeVolume(r.steps * 5)
            levelTimer.restart()
        }
        // While scrolling, the level shows in a bubble: a tooltip hides as soon as the wheel turns.
        showTip: !levelTimer.running
        Timer {
            id: levelTimer
            interval: 1500
        }
        Rectangle {
            objectName: "volumeBubble"
            visible: levelTimer.running
            anchors.top: parent.bottom
            anchors.topMargin: 8
            anchors.horizontalCenter: parent.horizontalCenter
            width: 96
            height: 30
            radius: 15
            z: 50
            color: palette.alternateBase
            border.color: palette.dark
            Row {
                anchors.centerIn: parent
                spacing: 8
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 44
                    height: 4
                    radius: 2
                    color: palette.button
                    Rectangle {
                        width: SystemStatus.muted ? 0 : parent.width * Math.min(100, SystemStatus.volume) / 100
                        height: parent.height
                        radius: parent.radius
                        color: palette.accent
                    }
                }
                Text {
                    objectName: "volumeBubbleText"
                    anchors.verticalCenter: parent.verticalCenter
                    text: SystemStatus.muted ? "Muted" : SystemStatus.volume + "%"
                    color: palette.windowText
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
            }
        }
    }
    QuickButton {
        objectName: "qb-wifi"
        label: "Wi-Fi (right-click for networks)"
        on: SystemStatus.wifi
        iconName: SystemStatus.wifi ? "network-wireless" : "network-wireless-disconnected"
        onClicked: SystemStatus.setWifi(!SystemStatus.wifi)
        onRightClicked: {
            btPopup.close()
            devicesMenu.close()
            wifiPopup.visible ? wifiPopup.close() : wifiPopup.open()
        }
        WifiPopup {
            id: wifiPopup
            objectName: "wifiPopup"
            y: parent.height + 8
            x: parent.width - width
            powered: SystemStatus.wifi
            maxHeight: quick.menuRoom
            networks: wifiLoader.item ? wifiLoader.item.networks : []
            busy: wifiLoader.item ? wifiLoader.item.busy : ""
            canJoin: security => !wifiLoader.item || wifiLoader.item.canJoin(security)
            onConnectRequested: (ssid, password) => { if (wifiLoader.item) wifiLoader.item.connectTo(ssid, password) }
            onRescanRequested: if (wifiLoader.item) wifiLoader.item.rescan()
            onPowerRequested: SystemStatus.setWifi(true)
            onSettingsRequested: {
                close()
                SystemStatus.openSettings("kcm_networkmanagement")
            }
        }
    }
    QuickButton {
        objectName: "qb-bluetooth"
        label: quick.btSummary.label + " (right-click for devices)"
        badge: quick.btSummary.badge
        onRightClicked: {
            wifiPopup.close()
            devicesMenu.close()
            btPopup.visible ? btPopup.close() : btPopup.open()
        }
        BluetoothDevices {
            id: btPopup
            objectName: "btPopup"
            // AirPods' battery isn't among what Bluetooth itself knows.
            devices: (btLoader.item ? btLoader.item.paired : []).map(d => {
                const known = quick.devices.find(k => k.id === d.path)
                return d.battery < 0 && known ? Object.assign({}, d, { battery: known.battery }) : d
            })
            busy: btLoader.item ? btLoader.item.busy : ""
            powered: SystemStatus.bluetooth
            y: parent.height + 8
            x: parent.width - width
            onConnectRequested: path => { if (btLoader.item) btLoader.item.connectDevice(path) }
            onDisconnectRequested: path => { if (btLoader.item) btLoader.item.disconnectDevice(path) }
            onPowerRequested: SystemStatus.setBluetooth(true)
            onSettingsRequested: {
                close()
                SystemStatus.openSettings("kcm_bluetooth")
            }
        }
        on: SystemStatus.bluetooth
        iconName: "network-bluetooth-activated"
        onClicked: SystemStatus.setBluetooth(!SystemStatus.bluetooth)
    }
    QuickButton {
        objectName: "qb-dnd"
        label: "Do not disturb"
        on: SystemStatus.dnd
        iconName: "notifications-disabled"
        onClicked: SystemStatus.setDnd(!SystemStatus.dnd)
    }
    QuickButton {
        objectName: "qb-awake"
        label: "Keep screen awake"
        on: SystemStatus.keepAwake
        iconName: "system-suspend-inhibited"
        onClicked: SystemStatus.setKeepAwake(!SystemStatus.keepAwake)
    }
    QuickButton {
        objectName: "qb-screenshot"
        label: "Screenshot"
        iconName: "camera-photo-symbolic"
        onClicked: SystemStatus.screenshot()
    }
    QuickButton {
        objectName: "qb-lock"
        label: "Lock screen"
        iconName: "system-lock-screen-symbolic"
        onClicked: SystemStatus.lock()
    }

    component QuickButton: Rectangle {
        id: button
        property string iconName
        property string label
        property bool on: false
        property string badge: ""
        property bool showTip: true
        signal clicked()
        signal rightClicked()
        signal scrolled(int delta)
        // The panel's keyboard cursor: Enter clicks, Shift+Enter right-clicks.
        readonly property bool keyClickable: true
        property bool keyInside: false
        function keyClick(right) { right ? rightClicked() : clicked() }

        readonly property string key: objectName.slice(3)
        // Whether there's anything for it to show.
        property bool wanted: true
        readonly property bool shown: wanted && !quick.hidden.includes(key)
        visible: shown
        onShownChanged: quick.place()
        z: row.dragging === key ? 5 : 0
        Behavior on x {
            enabled: row.dragging !== "" && row.dragging !== button.key
            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
        }
        anchors.verticalCenter: parent.verticalCenter
        width: 30
        height: 30
        radius: 15
        color: on ? palette.accent : palette.base
        border.color: palette.mid
        border.width: quick.arranging ? 1 : 0

        Kirigami.Icon {
            visible: button.iconName !== ""
            anchors.centerIn: parent
            width: 15
            height: 15
            source: button.iconName
            color: parent.on ? "#ffffff" : palette.windowText
            isMask: true
        }
        Rectangle {
            visible: button.badge !== ""
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: -4
            anchors.bottomMargin: -3
            width: Math.max(16, badgeText.implicitWidth + 6)
            height: 13
            radius: 6.5
            color: Number(button.badge) <= 15 ? "#ff6b6b" : palette.button
            border.color: palette.window
            Text {
                id: badgeText
                anchors.centerIn: parent
                text: button.badge
                color: Number(button.badge) <= 15 ? "#ffffff" : palette.windowText
                font.pixelSize: 8
                font.weight: Font.Bold
            }
        }
        Grip {
            id: area
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: mouse => {
                if (!quick.arranging)
                    mouse.button === Qt.RightButton ? button.rightClicked() : button.clicked()
            }
            onWheel: wheel => button.scrolled(L.scrollAmount(wheel.angleDelta.y, wheel.inverted))
        }
        QQC.ToolTip.visible: (area.containsMouse || button.keyInside) && button.showTip && quick.openMenu === null && !quick.arranging
        QQC.ToolTip.text: button.label
        QQC.ToolTip.delay: 500
    }
}
