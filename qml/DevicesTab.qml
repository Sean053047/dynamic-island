import QtQuick
import "logic.js" as L

// The Devices tab: the battery of everything wireless that's connected. One device gets the whole
// tab, with its settings beside it; more share it, and the names above or a click on a card pick one.
Item {
    id: tab

    // From L.deviceList.
    property var devices: []
    // The one the quick button shows, by id.
    property string shownId: ""
    // A Logi Bolt receiver that may not be read yet.
    property bool blocked: false
    // The device to see on its own, by id; empty for all of them.
    property string chosen: ""
    signal mainPicked(string id)
    signal settingPicked(string id, string key, int value)

    readonly property var shown: {
        const one = devices.filter(d => d.id === chosen)
        return one.length ? one : devices
    }
    readonly property var grid: L.deviceGrid(shown.length)
    readonly property bool withSettings: shown.length === 1 && L.deviceSettings(shown[0]).length > 0

    Row {
        id: names
        objectName: "deviceNames"
        visible: tab.devices.length > 1
        height: visible ? 30 : 0
        spacing: 6
        Pill {
            objectName: "deviceAll"
            height: 28
            text: "All"
            selected: tab.shown.length > 1
            onClicked: tab.chosen = ""
        }
        Repeater {
            model: tab.devices
            delegate: Pill {
                required property var modelData
                required property int index
                objectName: "deviceName" + index
                height: 28
                // Long names give way, so the row stays on the panel.
                text: L.shorten(modelData.name, Math.max(6, Math.floor(100 / tab.devices.length)))
                selected: tab.shown.length === 1 && tab.shown[0].id === modelData.id
                onClicked: tab.chosen = modelData.id
            }
        }
    }

    Grid {
        id: cards
        anchors.top: names.bottom
        anchors.topMargin: names.visible ? 12 : 0
        anchors.left: parent.left
        width: tab.withSettings ? 300 : parent.width
        anchors.bottom: note.top
        anchors.bottomMargin: note.visible ? 8 : 0
        columns: tab.grid.columns
        spacing: 12
        Repeater {
            model: tab.shown
            delegate: DeviceCard {
                required property var modelData
                required property int index
                objectName: "deviceCard" + index
                device: modelData
                width: (cards.width - cards.spacing * (tab.grid.columns - 1)) / tab.grid.columns
                height: (cards.height - cards.spacing * (tab.grid.rows - 1)) / tab.grid.rows
            }
        }
    }

    Rectangle {
        visible: tab.withSettings
        anchors.left: cards.right
        anchors.leftMargin: 12
        anchors.right: parent.right
        anchors.top: cards.top
        anchors.bottom: cards.bottom
        radius: 18
        color: palette.base
        DeviceSettings {
            objectName: "deviceSettings"
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 12
            anchors.topMargin: 10
            anchors.bottomMargin: 10
            device: tab.withSettings ? tab.shown[0] : null
            onChanged: (key, value) => tab.settingPicked(tab.shown[0].id, key, value)
        }
    }

    Text {
        objectName: "devicesEmpty"
        visible: tab.devices.length === 0
        anchors.centerIn: parent
        text: "No wireless devices connected"
        color: palette.placeholderText
        font.pixelSize: 13
    }
    Text {
        id: note
        objectName: "devicesBlocked"
        visible: tab.blocked
        height: visible ? implicitHeight : 0
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(implicitWidth, parent.width)
        elide: Text.ElideRight
        text: "To see the battery of what's on your Logi Bolt receiver, run  dyctl logitech  in a terminal once"
        color: palette.placeholderText
        font.pixelSize: 12
    }

    component DeviceCard: Rectangle {
        id: card
        property var device: ({})
        readonly property var pods: device.pods || null
        // Enough room for the big picture.
        readonly property bool tall: height >= 200
        readonly property bool main: tab.shownId === device.id
        radius: 18
        color: palette.base
        border.color: main && tab.devices.length > 1 ? palette.mid : "transparent"

        MouseArea {
            objectName: "deviceCardArea"
            enabled: tab.shown.length > 1
            visible: enabled
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: tab.chosen = card.device.id
        }

        Text {
            id: title
            anchors.left: parent.left
            anchors.right: mainWord.left
            anchors.margins: 16
            anchors.top: parent.top
            anchors.topMargin: card.tall ? 16 : 12
            text: card.device.name || ""
            color: palette.windowText
            font.pixelSize: 14
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        // Which one the quick button shows; there's nothing to pick with one device.
        Text {
            id: mainWord
            objectName: "deviceMain"
            visible: tab.devices.length > 1
            width: visible ? implicitWidth : 0
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.baseline: title.baseline
            text: card.main ? "On the button" : "Show on the button"
            color: card.main ? palette.placeholderText : palette.accent
            font.pixelSize: 11
            MouseArea {
                enabled: !card.main
                anchors.fill: parent
                anchors.margins: -6
                cursorShape: Qt.PointingHandCursor
                onClicked: tab.mainPicked(card.device.id)
            }
        }

        // AirPods: one picture of where both sides are, and the batteries below it.
        Column {
            id: podsView
            objectName: "podsView"
            visible: card.pods !== null && !L.podsSingle(card.pods)
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: title.bottom
            anchors.topMargin: Math.max(2, (card.height - title.y - title.height - height) / 2 - 4)
            spacing: card.tall ? 6 : 2
            PodsScene {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(260, card.width - 24)
                height: card.tall ? Math.min(150, width * 150 / 260, card.height - 150) : Math.max(40, card.height - 76)
                pods: podsView.visible ? card.pods : null
            }
            Text {
                objectName: "deviceLevel"
                visible: card.tall
                anchors.horizontalCenter: parent.horizontalCenter
                text: card.device.battery >= 0 ? card.device.battery + "%" : "–"
                color: L.levelColor(card.device.battery, palette.windowText)
                font.pixelSize: 32
                font.weight: Font.Light
                font.features: { "tnum": 1 }
            }
            Text {
                objectName: "podsWord"
                visible: card.tall
                anchors.horizontalCenter: parent.horizontalCenter
                text: L.podsWord(card.pods)
                color: palette.placeholderText
                font.pixelSize: 12
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 14
                Repeater {
                    model: ["left", "right", "box"]
                    delegate: PodLevel {
                        required property string modelData
                        side: modelData
                        pods: card.pods
                    }
                }
            }
        }

        // Anything else, and AirPods that haven't answered yet: one battery.
        Column {
            objectName: "oneBattery"
            visible: card.pods === null || L.podsSingle(card.pods)
            anchors.centerIn: parent
            anchors.verticalCenterOffset: 12
            spacing: card.tall ? 14 : 6
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 18
                DeviceIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: card.tall ? 64 : 34
                    height: width
                    device: Object.assign({}, card.device, { pods: null })
                }
                Text {
                    objectName: "deviceLevel"
                    anchors.verticalCenter: parent.verticalCenter
                    text: card.device.battery >= 0 ? card.device.battery + "%" : "–"
                    color: L.levelColor(card.device.battery, palette.windowText)
                    font.pixelSize: card.tall ? 44 : 26
                    font.weight: Font.Light
                    font.features: { "tnum": 1 }
                }
            }
            LevelBar {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(220, card.width - 48)
                level: card.device.battery
                charging: !!card.device.charging
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: L.deviceStatus(card.device)
                color: palette.placeholderText
                font.pixelSize: 12
            }
        }
    }

    component PodLevel: Row {
        id: part
        property var pods: null
        // "left", "right" or "box".
        property string side
        readonly property var info: part.pods ? part.pods[side] : ({ level: -1, charging: false, live: false })
        // An old level, from when it was last connected.
        opacity: part.info.live ? 1 : 0.5
        spacing: 4
        Text {
            text: part.side === "box" ? "Case" : part.side === "left" ? "L" : "R"
            color: palette.placeholderText
            font.pixelSize: 12
        }
        Text {
            objectName: "podLevel-" + part.side
            text: part.info.level >= 0 ? part.info.level + "%" : "–"
            color: part.info.charging ? "#30d158" : L.levelColor(part.info.level, palette.windowText)
            font.pixelSize: 12
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
    }

    component LevelBar: Rectangle {
        property int level: -1
        property bool charging: false
        height: 5
        radius: 2.5
        color: palette.button
        Rectangle {
            width: parent.width * Math.max(0, Math.min(100, parent.level)) / 100
            height: parent.height
            radius: parent.radius
            color: parent.charging || parent.level > 15 ? "#30d158" : "#ff6b6b"
        }
    }
}
