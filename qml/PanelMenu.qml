import QtQuick

// A small list that opens from a button in the panel (Wi-Fi, Bluetooth, power). A plain item
// inside the island, not a Popup: a Popup lives in the window's overlay, outside
// the island, so the pointer on it counted as leaving the island (the panel closed) and where it
// hung below the island it took no clicks. The panel closes it on a click elsewhere.
Rectangle {
    id: menu

    property real padding: 12
    readonly property real availableWidth: width - 2 * padding
    readonly property bool opened: visible
    // What it shows; placed inside the padding.
    property Item contentItem: null
    readonly property bool hovered: visible && hover.hovered
    signal aboutToShow()

    function open() {
        if (visible)
            return
        aboutToShow()
        visible = true
    }
    function close() { visible = false }

    visible: false
    z: 10
    width: 260
    height: (contentItem ? contentItem.implicitHeight : 0) + 2 * padding
    radius: 14
    color: palette.alternateBase
    border.color: palette.dark

    onContentItemChanged: {
        if (!contentItem)
            return
        contentItem.parent = menu
        contentItem.x = Qt.binding(() => menu.padding)
        contentItem.y = Qt.binding(() => menu.padding)
        contentItem.width = Qt.binding(() => menu.availableWidth)
    }

    HoverHandler { id: hover }
    // Clicks between its rows stay on it instead of reaching what's underneath.
    MouseArea {
        readonly property bool keySkip: true
        anchors.fill: parent
        z: -1
    }
}
