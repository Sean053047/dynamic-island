import QtQuick
import "logic.js" as L

// What can be changed on one device: a row for each of L.deviceSettings, with a switch, a few choices
// or a slider.
Flickable {
    id: list

    // One of L.deviceList.
    property var device: null
    readonly property var rows: L.deviceSettings(device)
    signal changed(string key, int value)

    contentHeight: column.height
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Column {
        id: column
        width: list.width
        spacing: 2
        Repeater {
            // The number, not the rows: they're new objects after every change, and a slider would be
            // made again while it's dragged.
            model: list.rows.length
            delegate: Item {
                id: row
                required property int index
                readonly property var info: list.rows[index] || ({ key: "", label: "", type: "", value: 0, choices: [] })
                readonly property int at: info.choices ? info.choices.findIndex(c => c.value === info.value) : -1
                objectName: "setting-" + info.key
                width: column.width
                height: 38

                Text {
                    anchors.left: parent.left
                    anchors.right: control.left
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.info.label
                    color: palette.windowText
                    opacity: row.info.off ? 0.45 : 1
                    font.pixelSize: 13
                    elide: Text.ElideRight
                }
                Item {
                    id: control
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    height: parent.height
                    width: row.info.type === "switch" ? 38 : row.info.type === "few" ? few.width : row.info.type === "many" ? 190 : 230

                    // On or off.
                    Rectangle {
                        objectName: "switch-" + row.info.key
                        visible: row.info.type === "switch"
                        anchors.verticalCenter: parent.verticalCenter
                        width: 38
                        height: 22
                        radius: 11
                        color: row.info.value === 1 ? palette.accent : palette.button
                        Behavior on color { ColorAnimation { duration: 160 } }
                        Rectangle {
                            x: row.info.value === 1 ? 19 : 3
                            Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                            y: 3
                            width: 16
                            height: 16
                            radius: 8
                            color: "white"
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: list.changed(row.info.key, row.info.value === 1 ? 2 : 1)
                        }
                    }

                    // A few choices, all in sight.
                    Rectangle {
                        id: few
                        visible: row.info.type === "few"
                        anchors.verticalCenter: parent.verticalCenter
                        width: fewRow.width + 4
                        height: 28
                        radius: 14
                        color: palette.button
                        Row {
                            id: fewRow
                            x: 2
                            y: 2
                            Repeater {
                                model: row.info.type === "few" ? row.info.choices.length : 0
                                delegate: Rectangle {
                                    id: choice
                                    required property int index
                                    readonly property var one: row.info.choices[index] || ({ label: "", value: -1 })
                                    objectName: "choice-" + row.info.key + "-" + one.value
                                    width: word.implicitWidth + 20
                                    height: 24
                                    radius: 12
                                    color: row.at === index ? palette.windowText : "transparent"
                                    Text {
                                        id: word
                                        anchors.centerIn: parent
                                        text: choice.one.label
                                        color: row.at === choice.index ? palette.window : palette.windowText
                                        font.pixelSize: 12
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: if (row.at !== choice.index) list.changed(row.info.key, choice.one.value)
                                    }
                                }
                            }
                        }
                    }

                    // More of them: one at a time.
                    Item {
                        visible: row.info.type === "many"
                        anchors.fill: parent
                        Arrow {
                            objectName: "back-" + row.info.key
                            anchors.left: parent.left
                            text: "◀"
                            onClicked: row.step(-1)
                        }
                        Text {
                            objectName: "value-" + row.info.key
                            anchors.centerIn: parent
                            text: row.at >= 0 ? row.info.choices[row.at].label : "–"
                            color: palette.windowText
                            font.pixelSize: 13
                        }
                        Arrow {
                            objectName: "next-" + row.info.key
                            anchors.right: parent.right
                            text: "▶"
                            onClicked: row.step(1)
                        }
                    }

                    // A number. It's sent once the hand rests, not for every pixel.
                    Item {
                        id: number
                        visible: row.info.type === "slider"
                        anchors.fill: parent
                        property int held: -1
                        readonly property int shown: held >= 0 ? held : row.info.value
                        VolumeSlider {
                            objectName: "slider-" + row.info.key
                            anchors.verticalCenter: parent.verticalCenter
                            x: 8
                            width: parent.width - 66
                            dimmed: !!row.info.off
                            value: number.visible ? (number.shown - row.info.least) / (row.info.most - row.info.least) : 0
                            onMoved: v => {
                                number.held = L.stepped(row.info, v)
                                rest.restart()
                            }
                        }
                        Text {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: number.shown + (row.info.unit || "")
                            color: palette.placeholderText
                            font.pixelSize: 12
                            font.features: { "tnum": 1 }
                        }
                        Timer {
                            id: rest
                            interval: 180
                            onTriggered: {
                                const to = number.held
                                list.changed(row.info.key, to)
                                number.held = -1
                            }
                        }
                    }
                }
                function step(by) {
                    const n = info.choices.length
                    list.changed(info.key, info.choices[(Math.max(0, at) + by + n) % n].value)
                }
            }
        }
    }

    component Arrow: Text {
        id: arrow
        signal clicked()
        anchors.verticalCenter: parent.verticalCenter
        width: 28
        height: 28
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        color: arrowArea.containsMouse ? palette.accent : palette.windowText
        font.pixelSize: 12
        MouseArea {
            id: arrowArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: arrow.clicked()
        }
    }
}
