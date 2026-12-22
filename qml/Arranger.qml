import QtQuick
import "logic.js" as L

// The order of a row whose items can be dragged to another place: the tabs, or the quick buttons.
// The row places its items itself; this keeps the order and follows the drag.
QtObject {
    id: arranger

    // Every key in order, also of items not showing now.
    property var order: []
    // Returns the ones showing, in the order `shown` gives, with their places: [{ key, x, w }].
    property var slots: () => []
    // The order to show: the one being dragged into, else the saved one.
    property var draft: null
    readonly property var shown: draft || order
    // The key being pressed, and whether it has moved: a small shake is still a click.
    property string dragging: ""
    property bool moved: false
    // Its left edge now.
    property real left: 0
    property real pressedAt: 0
    property real grab: 0
    signal dropped(var order)

    // x: the pointer, itemX: the item's left edge, both where the slots are measured.
    function begin(key, x, itemX) {
        dragging = key
        moved = false
        pressedAt = x
        grab = x - itemX
        left = itemX
    }
    function follow(x) {
        if (!dragging || (!moved && Math.abs(x - pressedAt) < 5))
            return
        moved = true
        const places = slots()
        const last = places[places.length - 1], mine = places.find(s => s.key === dragging)
        if (!mine)
            return
        left = Math.max(places[0].x, Math.min(last.x + last.w - mine.w, x - grab))
        const next = L.dragOrder(shown, places, dragging, left)
        if (next.join() !== shown.join())
            draft = next
    }
    function end() {
        const next = draft
        dragging = ""
        moved = false
        if (next)
            dropped(next)
        draft = null
    }
    // One place to the left (-1) or right (1), with the keyboard.
    function step(key, dir) {
        const places = slots()
        const other = places[places.findIndex(s => s.key === key) + dir]
        if (places.some(s => s.key === key) && other)
            dropped(L.moveBeside(order, key, other.key, dir > 0))
    }
}
