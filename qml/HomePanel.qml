import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami
import Island
import "logic.js" as L

Item {
    id: panel
    objectName: "homePanel"

    property var player: null
    property var playerChoices: []
    signal playerPicked(var p)
    property string artUrl: ""
    // Fill for music progress and volume, and the colour of active music toggles.
    property color musicTint: palette.brightText
    property color accentTint: palette.accent
    // The island's song clock, for the Music tab.
    property var songClock: null
    // While the pill's cover flies into the panel, the panel's own cover stays hidden.
    property bool coverHidden: false
    property var lyrics: null
    // The Music tab's lyrics box, and its button being pressed.
    property bool showLyrics: true
    signal lyricsPicked(bool on)
    property var holidays: null
    property bool observances: true
    // The cover the pill's cover lands on: the Home card's or the Music tab's, or null.
    function coverTarget() {
        if (tab === "home")
            return findCover(homeTab, "cardCover")
        if (tab === "music")
            return findCover(musicTab, "musicCover")
        return null
    }
    function findCover(item, name) {
        if (!item)
            return null
        if (item.objectName === name)
            return item
        for (let i = 0; i < item.children.length; ++i) {
            const found = findCover(item.children[i], name)
            if (found)
                return found
        }
        return null
    }
    property var timer: null
    property var weather: null
    property var calendar: null
    property bool hour12: false
    property string tab: "home"
    // Esc closes the panel. A focused search box handles its own Esc first.
    signal closeRequested()
    // P keeps the panel open, or lets it go.
    signal pinRequested()
    // Files are being dragged over the shelf.
    readonly property bool dragOver: shelfLoader.item !== null && shelfLoader.item.dragOver
    focus: true
    // Esc closes an open list first, then the panel.
    Keys.onEscapePressed: {
        if (menuShown) {
            closeMenus()
        } else if (arranging) {
            arranging = false
        } else {
            closeRequested()
        }
    }
    // A list closing (or its password field) leaves the keys with the panel again.
    onMenuShownChanged: if (!menuShown) forceActiveFocus()
    // Rearranging: the tabs, the quick buttons and Home's cards are dragged instead of clicked. Holding
    // down a tab or quick button starts it, or a right-click on the settings button.
    property bool arranging: false
    onArrangingChanged: if (arranging) closeMenus()
    // The user's orders, as lists of keys (see L.TAB_KEYS); empty for the default.
    property var tabOrder: []
    property var hiddenTabs: []
    property var buttonOrder: []
    property var homeOrder: []
    // what: "tabs", "buttons" or "home". An empty order is back to the default.
    signal arranged(string what, var order)
    function resetOrder() {
        for (const what of ["tabs", "buttons", "home"])
            arranged(what, [])
    }
    // Ctrl+← →: the tab or quick button under the cursor moves one place.
    function moveItem(dir) {
        const item = cursorItem || barItem()
        if (tabBarItems().includes(item))
            tabRow.step(barTabKey(item), dir)
        else if (quickSlot.item && item && item !== powerButton && buttonItems().includes(item) && item.key)
            quickSlot.item.move(item.key, dir)
        else
            return
        setCursor(item)
    }

    // The keyboard cursor. ← → walk along the tabs, or along the buttons (power, quick buttons,
    // settings) once Tab went there; ↓ goes into
    // the tab or the open list below, where the arrows move to the nearest thing that can be
    // clicked, and ↑ past the first one comes back. Enter clicks, Shift+Enter right-clicks.
    // Anything with a MouseArea, a button or a text box is found by itself. An item can opt out with
    // keySkip, handle its own keys with keyClickable + keyClick(right) (and keyStep(dir) for ← →),
    // or be told the cursor is inside it with a keyInside property.
    property Item cursorItem: null
    property bool navigating: false
    property Item lastBar: null
    property rect lastRect
    readonly property Item openMenu: powerMenu.visible ? powerMenu
        : quickSlot.item !== null && quickSlot.item.openMenu ? quickSlot.item.openMenu : null
    readonly property bool inText: isText(Window.activeFocusItem) || grabsKeyboard
    // Enter in a text box can move the focus away before the key gets here; it isn't a click then.
    property bool leftText: false
    onInTextChanged: if (!inText) {
        leftText = true
        Qt.callLater(() => leftText = false)
    }

    function isText(item) { return item instanceof TextInput || item instanceof TextEdit }
    function keyTargets(item, out) {
        if (!item || !item.visible || !item.enabled || item.opacity === 0)
            return out
        if (item.keyClickable === true || isText(item) || item instanceof QQC.AbstractButton) {
            out.push(item)
            return out
        }
        if (item instanceof MouseArea && item.keySkip !== true)
            out.push(item)
        for (const child of item.children)
            keyTargets(child, out)
        return out
    }
    function keyRect(item) { return item.mapToItem(panel, 0, 0, item.width, item.height) }
    function flickableOf(item) {
        for (let i = item.parent; i && i !== panel; i = i.parent)
            if (i instanceof Flickable)
                return i
        return null
    }
    // Not scrolled out of its list.
    function inView(item) {
        const f = flickableOf(item)
        if (!f)
            return true
        const y = item.mapToItem(f, 0, item.height / 2).y
        return y >= 0 && y <= f.height
    }
    // The top has two parts: the tabs, and the buttons (power, quick buttons, settings).
    // Left to right: rearranged ones aren't in the order they were made.
    function leftToRight(items) { return items.sort((a, b) => keyRect(a).x - keyRect(b).x) }
    function tabBarItems() { return leftToRight(keyTargets(tabs, [])) }
    function buttonItems() { return keyTargets(powerButton, []).concat(leftToRight(keyTargets(quickSlot, [])), keyTargets(settingsButton, [])) }
    function barItems() { return tabBarItems().concat(buttonItems()) }
    function barTabKey(item) { return item.parent && item.parent.modelData ? item.parent.modelData.key || "" : "" }
    function belowItems() {
        if (openMenu)
            return keyTargets(openMenu, [])
        return keyTargets(arrangeBar, keyTargets(undoBar, keyTargets(tabContent, [])))
    }
    // With stay, nothing scrolls: the item is under the pointer already.
    function setCursor(item, stay) {
        mouseLast = false
        for (let i = cursorItem; i && i !== panel; i = i.parent)
            if (i.keyInside === true)
                i.keyInside = false
        cursorItem = item
        if (!item)
            return
        navigating = true
        for (let i = item; i && i !== panel; i = i.parent)
            if (i.keyInside === false)
                i.keyInside = true
        lastRect = keyRect(item)
        if (stay)
            return
        const f = flickableOf(item)
        if (item.parent.parent === tabsView) {
            tabs.centre()
        } else if (f) {
            const y = item.mapToItem(f.contentItem, 0, 0).y
            const to = Math.max(Math.min(f.contentY, y - 4), y + item.height + 4 - f.height)
            f.contentY = Math.max(f.originY, Math.min(to, f.originY + f.contentHeight - f.height))
        }
        lastRect = keyRect(item)
    }
    function hideCursor() {
        navigating = false
        setCursor(null)
    }
    // Back to the top: where the cursor left it, or the open tab.
    function barItem() {
        const bar = barItems()
        return bar.includes(lastBar) ? lastBar : bar.find(i => barTabKey(i) === tab) || bar[0] || null
    }
    // The item under the cursor went away (deleted, or its list was rebuilt): the nearest one takes over.
    function recoverCursor() {
        if (!navigating || (cursorItem && cursorItem.visible && cursorItem.enabled))
            return
        const mid = r => Qt.point(r.x + r.width / 2, r.y + r.height / 2)
        const at = mid(lastRect)
        const far = i => { const p = mid(keyRect(i)); return Math.hypot(p.x - at.x, p.y - at.y) }
        const below = lastRect.y >= tabContent.y - 10 ? belowItems().filter(inView) : []
        setCursor(below.length ? below.reduce((a, b) => far(b) < far(a) ? b : a) : barItem())
    }
    onCursorItemChanged: if (!cursorItem && navigating) Qt.callLater(recoverCursor)
    Connections {
        target: panel.cursorItem
        function onVisibleChanged() { Qt.callLater(panel.recoverCursor) }
        function onEnabledChanged() { Qt.callLater(panel.recoverCursor) }
    }
    // A list that closed gives the cursor back to the button it came from.
    onOpenMenuChanged: if (!openMenu && navigating && !barItems().includes(cursorItem)) setCursor(barItem())

    function moveCursor(dir) {
        const bar = barItems()
        const onBar = !cursorItem || bar.includes(cursorItem)
        if (onBar && (dir === "left" || dir === "right")) {
            // Within its own part, up to its ends; Tab goes from one part to the other.
            const buttons = buttonItems()
            const part = buttons.includes(cursorItem) ? buttons : tabBarItems()
            // -1 in a tab without a button here: → goes to the first one.
            const at = part.indexOf(cursorItem || part.find(i => barTabKey(i) === tab))
            const next = part[Math.max(0, Math.min(part.length - 1, at + (dir === "left" ? -1 : 1)))]
            closeMenus()
            lastBar = next
            setCursor(next)
            const key = barTabKey(next)
            if (key)
                tab = key
            return
        }
        if (onBar) {
            if (dir === "up")
                return
            const from = cursorItem || barItem()
            // Notes: ↓ is what starts the typing.
            if (!openMenu && tab === "notes" && notesTab.item) {
                lastBar = from
                setCursor(notesTab.item.textBox)
                notesTab.item.startTyping()
                return
            }
            const below = belowItems().filter(inView)
            const n = from ? L.keyNext(keyRect(from), below.map(keyRect), "down", Infinity) : -1
            if (n >= 0) {
                lastBar = from
                setCursor(below[n])
            }
            return
        }
        if (cursorItem.keyStep && (dir === "left" || dir === "right")) {
            cursorItem.keyStep(dir === "left" ? -1 : 1)
            return
        }
        // Its list went on without it (the lyrics follow the song): from the middle of what shows now.
        const inList = flickableOf(cursorItem)
        if (inList && !inView(cursorItem)) {
            const middle = i => Math.abs(i.mapToItem(inList, 0, i.height / 2).y - inList.height / 2)
            const shown = belowItems().filter(i => flickableOf(i) === inList && inView(i))
            if (shown.length) {
                setCursor(shown.reduce((a, b) => middle(b) < middle(a) ? b : a))
                return
            }
        }
        // The rest of the same list first, even what's scrolled out of it.
        const others = belowItems().filter(i => i !== cursorItem)
        const list = flickableOf(cursorItem)
        const from = keyRect(cursorItem)
        for (const items of [list ? others.filter(i => flickableOf(i) === list) : [], others.filter(inView)]) {
            const n = L.keyNext(from, items.map(keyRect), dir)
            if (n >= 0) {
                setCursor(items[n])
                return
            }
        }
        if (dir === "up")
            setCursor(barItem())
    }
    // Tab: from the tabs or their content to the buttons, one button at a time, then back to the open tab.
    function tabCursor(back) {
        const buttons = buttonItems()
        // From a list, its button.
        const at = buttons.indexOf(openMenu ? lastBar : cursorItem)
        const to = at < 0 ? (back ? buttons.length - 1 : 0) : at + (back ? -1 : 1)
        closeMenus()
        const next = buttons[to] || tabBarItems().find(i => barTabKey(i) === tab) || buttons[0]
        lastBar = next
        setCursor(next)
    }
    // Whichever was used last is what Enter clicks: the ring, or once the mouse has moved, what it
    // points at. The arrows and Tab still start from the open tab then, not from a resting pointer.
    property bool mouseLast: false
    function itemAtPointer() {
        if (!pointer.hovered)
            return null
        const p = pointer.point.position
        const over = i => { const r = keyRect(i); return p.x >= r.x && p.x < r.x + r.width && p.y >= r.y && p.y < r.y + r.height }
        const list = openMenu ? belowItems().filter(i => inView(i) && over(i)) : []
        if (list.length)
            return list[list.length - 1]
        // Tabs scrolled out at the side still have a place there.
        const inTabs = p.x >= tabs.x + tabs.leftRoom && p.x < tabs.x + tabs.width - tabs.rightRoom
        const found = (inTabs ? tabBarItems() : []).concat(buttonItems(), openMenu ? [] : belowItems().filter(inView)).filter(over)
        // The last one is the innermost: a button inside a row.
        return found.length ? found[found.length - 1] : null
    }
    function clickCursor(right) {
        if (mouseLast) {
            const pointed = itemAtPointer()
            if (pointed)
                setCursor(pointed, true)
        }
        const item = cursorItem
        if (!item)
            return
        // A list it opens gives the cursor back to it.
        if (barItems().includes(item))
            lastBar = item
        if (item.keyClickable === true)
            item.keyClick(right)
        else if (right)
            return
        else if (isText(item))
            item.forceActiveFocus()
        else if (item instanceof QQC.AbstractButton)
            item.click()
        else
            item.clicked(null)
    }

    // The ring, inside the item it's on so it moves and scrolls along. A holder without a size, so a
    // Row or Column doesn't make room for it.
    Item {
        parent: panel.cursorItem || panel
        visible: panel.cursorItem !== null
        z: 100
        Rectangle {
            readonly property Item on: panel.cursorItem
            objectName: "keyCursor"
            x: -2
            y: -2
            width: on ? on.width + 4 : 0
            height: on ? on.height + 4 : 0
            radius: Math.min(height / 2, (on ? on.radius || (on.parent && on.parent.radius) || 6 : 0) + 2)
            color: "transparent"
            border.color: palette.accent
            border.width: 2
        }
    }
    // Moving the mouse puts the ring away. In the window's coordinates: the panel resizing under a
    // resting pointer isn't a move.
    HoverHandler {
        id: pointer
        property point last
        property bool seen: false
        onPointChanged: {
            const p = point.scenePosition
            // Where it was when the panel opened under it.
            if (!seen) {
                seen = true
                last = p
                return
            }
            if (Math.abs(p.x - last.x) + Math.abs(p.y - last.y) < 4)
                return
            last = p
            if (panel.navigating)
                panel.hideCursor()
            panel.mouseLast = true
        }
    }

    // 1-9 switch tabs; the arrows, Tab and Enter work the cursor; Space plays or pauses;
    // Shift+← → seek. A focused text box keeps its own keys, but ↑ ↓ leave it.
    Keys.onPressed: event => {
        const keys = panel.tabKeys
        const arrow = event.modifiers & Qt.ShiftModifier ? "" : ({ [Qt.Key_Left]: "left", [Qt.Key_Right]: "right", [Qt.Key_Up]: "up", [Qt.Key_Down]: "down" })[event.key] || ""
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (!event.isAutoRepeat && !panel.inText && !panel.leftText)
                panel.clickCursor(!!(event.modifiers & Qt.ShiftModifier))
            event.accepted = true
        } else if (arrow && (event.modifiers & Qt.ControlModifier) && (arrow === "left" || arrow === "right") && !panel.inText) {
            panel.moveItem(arrow === "left" ? -1 : 1)
            event.accepted = true
        } else if (arrow) {
            const typing = panel.inText
            if (!typing || arrow === "up" || arrow === "down") {
                if (typing) {
                    // From the box being typed in, wherever the cursor was.
                    if (panel.isText(panel.Window.activeFocusItem))
                        panel.setCursor(panel.Window.activeFocusItem)
                    panel.forceActiveFocus()
                }
                panel.moveCursor(arrow)
            }
            event.accepted = true
        } else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9 && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
            const n = event.key - Qt.Key_1
            if (n < keys.length)
                panel.tab = keys[n]
            event.accepted = true
        } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
            if (panel.inText)
                panel.forceActiveFocus()
            panel.tabCursor(event.key === Qt.Key_Backtab || !!(event.modifiers & Qt.ShiftModifier))
            event.accepted = true
        } else if (event.key === Qt.Key_P && event.modifiers === Qt.NoModifier && !panel.inText) {
            panel.pinRequested()
            event.accepted = true
        } else if (event.key === Qt.Key_Space && panel.player) {
            panel.player.PlayPause()
            event.accepted = true
        } else if ((event.key === Qt.Key_Left || event.key === Qt.Key_Right) && (event.modifiers & Qt.ShiftModifier) && panel.player && panel.player.canSeek !== false && panel.player.length > 0) {
            const step = (event.key === Qt.Key_Right ? 1 : -1) * 5000000
            // From the counted time: Plasma's copy of the position can be minutes behind.
            const from = panel.songClock ? panel.songClock.value : panel.player.position
            const to = Math.max(0, Math.min(panel.player.length - 1000000, from + step))
            panel.player.position = to
            if (panel.songClock)
                panel.songClock.moveTo(to)
            event.accepted = true
        }
    }
    // Off in unit tests: the buttons talk to the real system.
    property bool showQuickButtons: true
    property var quickHidden: []
    property bool showTime: true
    property bool showDate: true
    property var sound: null
    property var clipboard: null
    property var notes: null
    // TodoStore for the To-Do tab.
    property var todos: null
    property var updatePackages: []
    // Connected wireless devices (L.deviceList); mainDevice is the id of the one on the quick button.
    property var devices: []
    property string mainDevice: ""
    property bool receiverBlocked: false
    signal mainDevicePicked(string id)
    signal deviceSettingPicked(string id, string key, int value)
    signal upgradeRequested()
    property var shelf: []
    property bool showJoin: true
    property var links: []
    property var colors: []
    // NotificationHistory; its tab is shown only while saving is on.
    property var history: null
    property int newNotifications: 0
    signal notificationClicked(string desktopEntry, string origin)
    // Leaving the Notifications tab marks everything in it seen. The panel is destroyed on close, so that counts too.
    signal notificationsLeft()
    property string shownTab
    Component.onCompleted: shownTab = tab
    onTabChanged: {
        if (shownTab === "notifications")
            notificationsLeft()
        shownTab = tab
        tabs.slideNames()
        tabs.centre()
        // Switched from inside a tab (1-9): the cursor goes to the new tab's button.
        if (navigating && !barItems().includes(cursorItem)) {
            lastBar = null
            setCursor(barItem())
        }
    }
    Component.onDestruction: {
        if (tab === "notifications")
            notificationsLeft()
        // Closing the panel ends any undo offer; its image file (if any) can go.
        finishUndo()
    }
    signal colorPickRequested()
    signal copyRequested(string text)
    signal linkRequested(string url)
    readonly property var tabIcons: ({
        home: "go-home",
        music: "media-playback-start",
        timer: "chronometer",
        mixer: "view-media-equalizer",
        notifications: "notifications",
        todo: "view-list-symbolic",
        devices: "input-mouse-symbolic",
        system: "utilities-system-monitor-symbolic",
        clipboard: "edit-paste-symbolic",
        notes: "document-edit-symbolic",
        shelf: "folder-download-symbolic",
        links: "link-symbolic",
        color: "color-picker-symbolic"
    })
    readonly property var shownTabs: L.shownTabs(tabOrder, hiddenTabs, history !== null && history.settings.save)
    // Every tab there is a button for; tabRow has their order. A tab switched off has none, but still
    // opens from elsewhere: a dropped file, the clipboard shortcut, a right-click on Volume.
    readonly property var tabList: L.TAB_KEYS.filter(k => k === "divider" || visibleKeys.split(" ").includes(k)).map(k =>
        k === "divider" ? { key: k, divider: true } : { key: k, label: L.TAB_NAMES[k], icon: tabIcons[k] })
    // As text, so that moving a tab doesn't make every button anew.
    readonly property string visibleKeys: L.TAB_KEYS.filter(k => shownTabs.includes(k)).join(" ")
    // With one side of it empty the divider only shows while rearranging, to be moved.
    readonly property bool dividing: arranging || L.dividesTabs(tabOrder, shownTabs)
    // The tabs the keyboard steps through, in order.
    readonly property var tabKeys: tabRow.shown.filter(k => tabList.some(t => t.key === k && !t.divider))
    // A list open from a button at the top (Wi-Fi, Bluetooth, power); a click elsewhere closes it.
    readonly property bool menuShown: powerMenu.visible || (quickSlot.item !== null && quickSlot.item.menuShown === true)
    function closeMenus() {
        powerMenu.close()
        if (quickSlot.item)
            quickSlot.item.closeMenus()
    }
    readonly property bool wantsKeyboard: tab === "clipboard" || tab === "notes" || tab === "todo"
                                          || (quickSlot.item !== null && quickSlot.item.wantsKeyboard === true)
                                          || grabsKeyboard
    // Typing a time in the Timer tab: the keys must reach it even when the panel opened on hover.
    readonly property bool grabsKeyboard: timerTab.item !== null && timerTab.item.typing === true
    // Home is shorter than the other tabs; the island shrinks to it. 0 means use the full height.
    readonly property real fitHeight: tab === "home" && arranging ? fullHeight + 52 : 0
    // The panel's height once open, the same on every tab.
    property real fullHeight: 388
    readonly property bool typing: (clipboardTab.item && clipboardTab.item.typing) || (notesTab.item && notesTab.item.typing)
                                   || (todoTab.item && todoTab.item.typing)
                                   || (quickSlot.item !== null && quickSlot.item.typing === true)
                                   || grabsKeyboard || false

    // "Deleted · Undo" for a few seconds after removing a note, clipboard item or task.
    // undo() puts it back; expire(), if given, runs once undo is no longer offered.
    property var pendingUndo: null
    function offerUndo(text, undo, expire) {
        finishUndo()
        pendingUndo = { text: text, undo: undo, expire: expire || null }
        undoTimer.restart()
    }
    function finishUndo() {
        const p = pendingUndo
        pendingUndo = null
        undoTimer.stop()
        if (p && p.expire)
            p.expire()
    }
    function runUndo() {
        const p = pendingUndo
        pendingUndo = null
        undoTimer.stop()
        if (p)
            p.undo()
    }
    property int undoMs: 6000
    Timer {
        id: undoTimer
        interval: panel.undoMs
        onTriggered: panel.finishUndo()
    }

    // Puts the keyboard where the current tab wants it: the clipboard's search box.
    function focusTab() {
        if (tab === "clipboard" && clipboardTab.item)
            clipboardTab.item.focusSearch()
    }

    signal settingsRequested()
    property var now: () => new Date()
    property date clock: now()
    function refreshClock() { clock = now() }

    Timer {
        interval: 10000
        repeat: true
        running: panel.visible
        onTriggered: panel.refreshClock()
    }

    // Always in the middle of the panel, whichever quick buttons are shown: power off (Plasma asks first, with its
    // countdown); right-click for restart, sleep, log out and lock too.
    Rectangle {
        id: powerButton
        objectName: "powerButton"
        // Enter and Shift+Enter with the keyboard cursor on it.
        readonly property bool keyClickable: true
        property bool keyInside: false
        function keyClick(right) {
            if (!right) {
                SystemStatus.power("ask")
                return
            }
            if (quickSlot.item)
                quickSlot.item.closeMenus()
            powerMenu.visible ? powerMenu.close() : powerMenu.open()
        }
        z: 10
        x: (panel.fullWidth - width) / 2
        anchors.verticalCenter: tabs.verticalCenter
        width: 30
        height: 30
        radius: 15
        color: powerArea.containsMouse ? "#ff6b6b" : palette.base
        Kirigami.Icon {
            anchors.centerIn: parent
            width: 15
            height: 15
            source: "system-shutdown"
            color: powerArea.containsMouse ? "#ffffff" : palette.windowText
            isMask: true
        }
        MouseArea {
            id: powerArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => powerButton.keyClick(mouse.button === Qt.RightButton)
        }
        QQC.ToolTip.visible: (powerArea.containsMouse || powerButton.keyInside) && !powerMenu.visible
        QQC.ToolTip.text: "Power off (right-click for more)"
        QQC.ToolTip.delay: 500
        PowerMenu {
            id: powerMenu
            objectName: "powerMenu"
            x: (parent.width - width) / 2
            y: parent.height + 8
            onChosen: key => SystemStatus.power(key)
        }
    }

    // A fixed share of the panel, so an open tab's name never pushes the buttons on the right.
    // When they don't all fit, a triangle at an edge says there are more that way.
    property real tabsShare: 0.46
    // How far the island reaches past the panel at the sides and bottom, and its bottom corners'
    // radius: the Music tab's glow goes out to them.
    property real edgeSide: 0
    property real edgeBottom: 0
    property real edgeRadius: 0
    // The width once open, so the tabs are in place while the island is still growing.
    property real fullWidth: width
    Rectangle {
        id: tabs
        objectName: "tabStrip"
        width: Math.round(panel.fullWidth * panel.tabsShare)
        height: 38
        radius: height / 2
        color: palette.base

        // The tabs are placed by hand, scrolled so the open one is in the middle, except near the
        // first and last tab, where the row stops at the edge.
        readonly property real gap: 2
        property real rowWidth: 0
        readonly property real scrollMax: Math.max(0, rowWidth + 8 - width)
        property real scroll: 0
        readonly property bool moreLeft: scroll > 1
        readonly property bool moreRight: scroll < scrollMax - 1
        // The triangles' room. It opens as far as the row has moved, so nothing pops in or out, and
        // the tabs are cut off beside it: they never pass behind a triangle.
        readonly property real arrowRoom: 36
        readonly property real leftRoom: Math.min(arrowRoom, scroll)
        readonly property real rightRoom: Math.min(arrowRoom, Math.max(0, scrollMax - scroll))
        // How far the wheel or a triangle moved the row from there; it goes back when a tab opens.
        property real nudge: 0
        onNudgeChanged: refresh()
        onWidthChanged: refresh()
        Component.onCompleted: refresh()

        // In the user's order.
        function tabItems() {
            const byKey = {}
            for (let i = 0; i < tabsRepeater.count; ++i) {
                const item = tabsRepeater.itemAt(i)
                if (item && !item.gone)
                    byKey[item.modelData.key] = item
            }
            return tabRow.shown.map(k => byKey[k]).filter(item => item)
        }
        // While a tab is dragged the row stays where it was, except near an edge, where it moves on
        // (see edgeScroll); -1 otherwise.
        property real held: -1
        property real pointerX: 0
        Arranger {
            id: tabRow
            order: L.orderKeys(panel.tabOrder, L.TAB_KEYS)
            slots: () => {
                let at = 4
                return tabs.tabItems().map(item => {
                    const slot = { key: item.modelData.key, x: at, w: item.width }
                    at += item.width + tabs.gap
                    return slot
                })
            }
            onShownChanged: {
                tabs.row = null
                tabs.refresh()
            }
            onLeftChanged: tabs.refresh()
            onDropped: order => panel.arranged("tabs", order)
        }
        // x: the pointer, in the strip.
        function beginDrag(item, x) {
            held = scroll
            pointerX = x
            tabRow.begin(item.modelData.key, x + scroll, item.x + leftRoom + scroll)
        }
        function drag(x) {
            pointerX = x
            tabRow.follow(x + scroll)
        }
        function endDrag() {
            if (held < 0)
                return
            const at = scroll
            tabRow.end()
            held = -1
            // From there back to the open tab in the middle.
            nudge = at - clamped(middle - width / 2)
            centre()
        }
        Timer {
            id: edgeScroll
            interval: 16
            repeat: true
            running: tabRow.moved && tabRow.dragging !== "" && tabs.scrollMax > 0
                     && (tabs.pointerX < tabs.arrowRoom || tabs.pointerX > tabs.width - tabs.arrowRoom)
            onTriggered: {
                tabs.held = tabs.clamped(tabs.held + (tabs.pointerX < tabs.arrowRoom ? -4 : 4))
                tabs.refresh()
                tabs.drag(tabs.pointerX)
            }
        }
        property real middle: 0

        // The open tab's name slides out while the last one's slides in. One value moves them all, so
        // the row is placed once per frame, not once for every tab that changed width.
        property real slide: 1
        property bool sliding: false
        // The tabs while they slide, so they aren't looked up on every frame.
        property var row: null
        function slideNames() {
            for (const item of tabItems())
                item.growFrom = item.grow
            slideMotion.restart()
        }
        NumberAnimation {
            id: slideMotion
            target: tabs
            property: "slide"
            from: 0
            to: 1
            duration: 280
            easing.type: Easing.OutCubic
        }
        // The last bit moves less than a third of a pixel: done already, instead of drawing the
        // panel a few more times for it.
        readonly property real slid: slide > 0.997 ? 1 : slide
        onSlidChanged: {
            row = row || tabItems()
            sliding = true
            for (const item of row)
                item.grow = item.growFrom + ((item.selected ? 1 : 0) - item.growFrom) * slid
            sliding = false
            refresh()
            if (slid === 1)
                row = null
        }
        function refresh() {
            const items = row || tabItems()
            let at = 4, sum = 0, weight = 0
            for (const item of items) {
                // While one name slides in and another out, the middle slides from tab to tab with them.
                sum += item.grow * (at + item.width / 2)
                weight += item.grow
                at += item.width + gap
            }
            rowWidth = at - 4 - gap
            if (weight > 0)
                middle = sum / weight
            scroll = clamped(held >= 0 ? held : clamped(middle - width / 2) + nudge)
            at = 4
            for (const item of items) {
                item.x = (tabRow.moved && tabRow.dragging === item.modelData.key ? tabRow.left : at) - scroll - leftRoom
                at += item.width + gap
            }
        }
        function clamped(x) { return Math.max(0, Math.min(scrollMax, x)) }
        // By the wheel or a triangle, as far as the edges.
        function scrollBy(d, animate) {
            const from = nudgeBack.running ? nudgeBack.to : nudge
            const home = clamped(middle - width / 2)
            const to = clamped(home + from + d) - home
            nudgeBack.stop()
            if (animate) {
                nudgeBack.to = to
                nudgeBack.start()
            } else {
                nudge = to
            }
        }
        function centre() {
            nudgeBack.stop()
            nudgeBack.to = 0
            if (nudge !== 0)
                nudgeBack.start()
        }

        // Once, after a rebuilt list is complete.
        Timer {
            id: tabsChanged
            interval: 0
            onTriggered: tabs.refresh()
        }
        // The tabs there are changed.
        function relist() {
            row = null
            tabsChanged.restart()
        }
        NumberAnimation {
            id: nudgeBack
            target: tabs
            property: "nudge"
            duration: 200
            easing.type: Easing.OutCubic
        }
        Item {
            id: tabsView
            objectName: "tabsView"
            x: tabs.leftRoom
            width: parent.width - tabs.leftRoom - tabs.rightRoom
            height: parent.height
            clip: true

            Repeater {
                id: tabsRepeater
                onItemAdded: tabs.relist()
                onItemRemoved: tabs.relist()
                model: panel.tabList
                delegate: Rectangle {
                    id: tabItem
                    required property var modelData
                    z: tabRow.dragging === modelData.key ? 5 : 0
                    Behavior on x {
                        enabled: tabRow.moved && tabRow.dragging !== "" && tabRow.dragging !== tabItem.modelData.key && !edgeScroll.running
                        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                    }
                    border.color: palette.mid
                    border.width: panel.arranging && !modelData.divider ? 1 : 0
                    readonly property bool selected: panel.tab === modelData.key
                    readonly property bool gone: !!modelData.divider && !panel.dividing
                    visible: !gone
                    onGoneChanged: {
                        tabs.row = null
                        tabs.refresh()
                    }
                    // One value drives the name, spacing, padding and background together, so the pill
                    // never lags behind the name sliding out. tabs.slide moves it, from growFrom.
                    property real grow: 0
                    property real growFrom: 0
                    Component.onCompleted: growFrom = grow = selected ? 1 : 0
                    objectName: modelData.divider ? "" : "tab-" + modelData.key
                    // Icons only; the open tab slides out to show its name.
                    width: modelData.divider ? 1 : tabFace.width + 16 + 8 * grow
                    height: modelData.divider ? 16 : 30
                    // Its name is sliding out or in: the ones after it move along.
                    onWidthChanged: if (!tabs.sliding) tabs.refresh()
                    anchors.verticalCenter: parent.verticalCenter
                    radius: modelData.divider ? 0 : 15
                    color: modelData.divider ? palette.button
                         : tabArea.containsMouse && !selected ? palette.alternateBase
                         : Qt.rgba(palette.button.r, palette.button.g, palette.button.b, grow)

                    // Placed by hand: a Row only lays itself out after the frame's other work, which
                    // meant placing the tabs again.
                    Item {
                        id: tabFace
                        visible: !modelData.divider
                        anchors.centerIn: parent
                        height: parent.height
                        readonly property real nameWidth: (7 + tabName.implicitWidth) * grow
                        width: 15 + nameWidth + (badge.visible ? 7 * grow + badge.width : 0)
                        Kirigami.Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 15
                            height: 15
                            source: modelData.icon || ""
                            color: selected || tabArea.containsMouse ? palette.windowText : palette.placeholderText
                            isMask: true
                        }
                        // Uncovers the name. The text keeps its size: at a new width on every frame it
                        // laid its letters out again each time.
                        Item {
                            x: 15 + 7 * grow
                            anchors.verticalCenter: parent.verticalCenter
                            width: tabName.implicitWidth * grow
                            height: tabName.height
                            clip: true
                            visible: grow > 0
                            Text {
                                id: tabName
                                objectName: "tabLabel-" + modelData.key
                                opacity: grow
                                text: modelData.label || ""
                                color: palette.windowText
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                            }
                        }
                        Rectangle {
                            id: badge
                            x: parent.width - width
                            objectName: modelData.key === "notifications" ? "notificationsBadge" : ""
                            visible: modelData.key === "notifications" && panel.newNotifications > 0
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(16, badgeText.implicitWidth + 10)
                            height: 16
                            radius: 8
                            color: "#ffb340"
                            Text {
                                id: badgeText
                                objectName: modelData.key === "notifications" ? "notificationsBadgeText" : ""
                                anchors.centerIn: parent
                                text: panel.newNotifications
                                color: "#1a1205"
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                font.features: { "tnum": 1 }
                            }
                        }
                    }
                    MouseArea {
                        id: tabArea
                        anchors.fill: parent
                        enabled: !modelData.divider
                        hoverEnabled: true
                        cursorShape: !panel.arranging ? Qt.ArrowCursor : pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                        function at(mouse) { return mapToItem(tabs, mouse.x, mouse.y).x }
                        // The end of a drag isn't a click on the tab.
                        property bool dragged: false
                        onClicked: {
                            if (!dragged)
                                panel.tab = tabItem.modelData.key
                            dragged = false
                        }
                        onPressed: mouse => {
                            dragged = false
                            if (panel.arranging)
                                tabs.beginDrag(tabItem, at(mouse))
                        }
                        onPressAndHold: mouse => {
                            if (panel.arranging)
                                return
                            panel.arranging = true
                            tabs.beginDrag(tabItem, at(mouse))
                        }
                        onPositionChanged: mouse => {
                            if (pressed && tabs.held >= 0) {
                                tabs.drag(at(mouse))
                                dragged = dragged || tabRow.moved
                            }
                        }
                        onReleased: tabs.endDrag()
                        onCanceled: tabs.endDrag()
                    }
                    QQC.ToolTip.visible: tabArea.containsMouse && !selected && !modelData.divider && !panel.arranging
                    QQC.ToolTip.text: modelData.label || ""
                    QQC.ToolTip.delay: 400
                }
            }
        }
        // The wheel over the tabs scrolls them sideways.
        WheelHandler {
            enabled: tabs.scrollMax > 0
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => tabs.scrollBy(-(event.angleDelta.y || event.angleDelta.x) / 2, false)
        }
        TabsArrow { objectName: "tabsMoreLeft"; toLeft: true; room: tabs.leftRoom }
        TabsArrow { objectName: "tabsMoreRight"; toLeft: false; room: tabs.rightRoom }
    }

    component TabsArrow: Item {
        id: arrow
        property bool toLeft: false
        // How far it has come out, up to its width.
        property real room: 0
        x: toLeft ? 0 : parent.width - width
        width: tabs.arrowRoom
        height: parent.height
        visible: room > 1
        opacity: room / width
        // The tabs fade out towards it instead of ending in a hard line.
        Rectangle {
            x: arrow.toLeft ? parent.width : -width
            width: 14
            height: parent.height
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: arrow.toLeft ? 0 : 1; color: tabs.color }
                GradientStop { position: arrow.toLeft ? 1 : 0; color: Qt.rgba(tabs.color.r, tabs.color.g, tabs.color.b, 0) }
            }
        }
        Rectangle {
            anchors.centerIn: parent
            width: 28
            height: 28
            radius: 14
            color: arrowArea.containsMouse ? palette.button : "transparent"
            Text {
                anchors.centerIn: parent
                text: arrow.toLeft ? "◀" : "▶"
                color: arrowArea.containsMouse ? palette.windowText : palette.text
                font.pixelSize: 17
            }
        }
        MouseArea {
            id: arrowArea
            // The keyboard reaches every tab without it.
            readonly property bool keySkip: true
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tabs.scrollBy((arrow.toLeft ? -1 : 1) * tabs.width / 2, true)
        }
    }

    Loader {
        id: quickSlot
        objectName: "quickSlot"
        anchors.right: settingsButton.left
        anchors.rightMargin: 6
        anchors.verticalCenter: tabs.verticalCenter
        active: panel.showQuickButtons
        source: "QuickButtons.qml"
        // Its lists hang over the tab content below.
        z: 10
    }
    Binding {
        target: quickSlot.item
        property: "menuRoom"
        value: panel.height - quickSlot.y - quickSlot.height - 12
        when: quickSlot.item !== null
    }
    Binding {
        target: quickSlot.item
        property: "hidden"
        value: panel.quickHidden
        when: quickSlot.item !== null
    }
    Connections {
        target: quickSlot.item
        ignoreUnknownSignals: true
        function onTabRequested(tab) { panel.tab = tab }
        function onArrangeRequested() { panel.arranging = true }
        function onMainPicked(id) { panel.mainDevicePicked(id) }
        function onArranged(order) { panel.arranged("buttons", order) }
    }
    Binding {
        target: quickSlot.item
        property: "order"
        value: L.orderKeys(panel.buttonOrder, L.BUTTON_KEYS)
        when: quickSlot.item !== null
    }
    Binding {
        target: quickSlot.item
        property: "arranging"
        value: panel.arranging
        when: quickSlot.item !== null
    }
    Binding {
        target: quickSlot.item
        property: "devices"
        value: panel.devices
        when: quickSlot.item !== null
    }

    Binding {
        target: quickSlot.item
        property: "mainId"
        value: panel.mainDevice
        when: quickSlot.item !== null
    }

    Rectangle {
        id: settingsButton
        objectName: "settingsButton"
        // Enter opens the settings, Shift+Enter starts and ends rearranging, like a right-click.
        readonly property bool keyClickable: true
        property bool keyInside: false
        function keyClick(right) { right ? panel.arranging = !panel.arranging : panel.settingsRequested() }
        anchors.right: parent.right
        anchors.verticalCenter: tabs.verticalCenter
        width: 30
        height: 30
        radius: 15
        color: settingsArea.containsMouse ? palette.button : palette.base
        Kirigami.Icon {
            anchors.centerIn: parent
            width: 15
            height: 15
            source: "configure"
            color: palette.windowText
            isMask: true
        }
        MouseArea {
            id: settingsArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: mouse => settingsButton.keyClick(mouse.button === Qt.RightButton)
        }
        QQC.ToolTip.visible: (settingsArea.containsMouse || settingsButton.keyInside) && !panel.arranging && !panel.menuShown
        QQC.ToolTip.text: "Settings (right-click to rearrange the panel)"
        QQC.ToolTip.delay: 500
    }

    Item {
        id: tabContent
        objectName: "tabContent"
        anchors.top: tabs.bottom
        anchors.topMargin: 16
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom

        // Three columns of cards, placed by hand so they can be dragged to another place.
        Item {
            id: homeTab
            objectName: "homeTab"
            anchors.fill: parent
            visible: panel.tab === "home"

            readonly property real gap: 26
            // Between cards; a full column brings them closer, down to leastGap.
            readonly property real cardGap: 18
            readonly property real leastGap: 8
            // The height there is: Home is as tall as the other tabs, so its cards share this.
            readonly property real tallest: panel.fullHeight - tabContent.y
            onTallestChanged: place()
            readonly property var saved: L.homeColumns(panel.homeOrder)
            property var draft: null
            readonly property var columns: draft || saved
            // The card being dragged, and where it's held.
            property string dragging: ""
            property bool moved: false
            property point holdAt
            // The columns' places, [{ x, w }]; they stay put during a drag.
            property var lanes: []
            onColumnsChanged: place()
            onWidthChanged: place()
            onDraggingChanged: place()
            onHoldAtChanged: place()
            Component.onCompleted: place()
            Connections {
                target: panel
                function onArrangingChanged() { homeTab.place() }
                function onFullWidthChanged() { homeTab.place() }
            }

            readonly property var cards: ({ music: musicCard, calendar: monthCalendar, weather: weatherCard, upnext: upNext,
                                            clock: homeClock, notifications: homeNotifications })
            function shownCards(col) { return col.map(k => cards[k]).filter(c => c.present) }
            function heightOf(col, without) {
                return shownCards(col).filter(c => c !== without).reduce((h, c) => h + (h > 0 ? leastGap : 0) + c.height, 0)
            }
            // The least a column takes: these two show fewer rows when there's less room.
            function leastOf(col) {
                return heightOf(col, homeNotifications) - (col.includes("upnext") ? Math.max(0, upNext.height - upNext.least) : 0)
            }
            function place() {
                if (!cards.notifications)
                    return
                if (dragging === "") {
                    const widths = L.homeWidths(columns, panel.fullWidth, gap, panel.arranging ? 120 : 0)
                    // While the island is still growing, the middle gives way.
                    const mid = widths[1] > 0 ? 1 : widths[0] > 0 ? 0 : 2
                    widths[mid] = Math.max(0, widths[mid] - Math.max(0, panel.fullWidth - width))
                    let x = 0
                    lanes = widths.map(w => {
                        const lane = { x: x, w: w }
                        x += w > 0 ? w + gap : 0
                        return lane
                    })
                }
                columns.forEach((col, i) => col.forEach(k => cards[k].width = lanes[i].w))
                // What's coming up shows as many events as fit beside the rest of its column, and
                // the notifications fill what is left in theirs.
                const beside = (key, card) => {
                    const rest = heightOf(columns.find(c => c.includes(key)), card)
                    return tallest - rest - (rest > 0 ? cardGap : 0)
                }
                upNext.room = beside("upnext", upNext) - (columns.some(c => c.includes("upnext") && c.includes("notifications")) ? cardGap - leastGap : 0)
                homeNotifications.room = beside("notifications", homeNotifications)
                let tall = 0
                columns.forEach((col, i) => {
                    const shown = shownCards(col)
                    const sum = shown.reduce((h, c) => h + c.height, 0)
                    const gap = shown.length > 1 ? Math.max(leastGap, Math.min(cardGap, (tallest - sum) / (shown.length - 1))) : 0
                    // An order saved when Home could grow may still be too tall: smaller, then.
                    const scale = Math.min(1, tallest / Math.max(1, sum + gap * (shown.length - 1)))
                    let y = 0
                    for (const card of shown) {
                        const held = moved && card.cardKey === dragging
                        card.scale = scale
                        card.x = held ? holdAt.x : lanes[i].x
                        card.y = held ? holdAt.y : y
                        y += (card.height + gap) * scale
                    }
                    tall = Math.max(tall, y - gap * scale)
                })
                implicitHeight = tall
            }
            // The place under the pointer for the dragged card: the nearest column, and above the
            // first card whose middle is below its top edge.
            property point grab
            property point pressedAt
            function begin(card, p) {
                pressedAt = p
                grab = Qt.point(p.x - card.x, p.y - card.y)
                moved = false
                holdAt = Qt.point(card.x, card.y)
                dragging = card.cardKey
            }
            function follow(p) {
                if (!dragging || (!moved && Math.abs(p.x - pressedAt.x) + Math.abs(p.y - pressedAt.y) < 5))
                    return
                moved = true
                const card = cards[dragging]
                const far = l => Math.max(l.x - p.x, p.x - l.x - l.w, 0)
                const near = lanes.reduce((best, l, i) => l.w > 0 && far(l) < far(lanes[best]) ? i : best, lanes.findIndex(l => l.w > 0))
                const col = columns[near].filter(k => k !== dragging)
                const top = p.y - grab.y
                let at = 0, y = 0
                for (const k of col) {
                    if (!shownCards([k]).length) {
                        ++at
                        continue
                    }
                    if (top < y + cards[k].height / 2)
                        break
                    y += cards[k].height + cardGap
                    ++at
                }
                const next = L.homeMove(columns, dragging, near, at)
                // Notifications shrink to what fits, so they always do; events do down to one.
                const fits = leastOf(next[near]) <= tallest || columns[near].includes(dragging)
                if (fits && L.homeList(next).join() !== L.homeList(columns).join())
                    draft = next
                holdAt = Qt.point(p.x - grab.x, p.y - grab.y)
            }
            function end() {
                const next = draft
                dragging = ""
                moved = false
                if (next)
                    panel.arranged("home", L.homeList(next))
                draft = null
            }

            MusicCard {
                id: musicCard
                readonly property string cardKey: "music"
                transformOrigin: Item.TopLeft
                readonly property bool present: true
                onHeightChanged: homeTab.place()
                player: panel.player
                clock: panel.songClock
                artUrl: panel.artUrl
                tint: panel.musicTint
                coverHidden: panel.coverHidden
            }
            MonthCalendar {
                id: monthCalendar
                readonly property string cardKey: "calendar"
                transformOrigin: Item.TopLeft
                readonly property bool present: true
                onHeightChanged: homeTab.place()
                calendar: panel.calendar
                holidays: panel.holidays
                observances: panel.observances
                onDayPicked: day => upNext.day = day
            }
            WeatherCard {
                id: weatherCard
                readonly property string cardKey: "weather"
                transformOrigin: Item.TopLeft
                readonly property bool present: true
                objectName: "weatherCard"
                onHeightChanged: homeTab.place()
                weather: panel.weather
                onForecastRequested: url => panel.linkRequested(url)
            }
            UpNext {
                id: upNext
                readonly property string cardKey: "upnext"
                transformOrigin: Item.TopLeft
                readonly property bool present: true
                objectName: "upNext"
                onHeightChanged: homeTab.place()
                calendar: panel.calendar
                holidays: panel.holidays
                observances: panel.observances
                onDayCleared: {
                    day = null
                    monthCalendar.selected = null
                }
                showJoin: panel.showJoin
                hour12: panel.hour12
                onLinkRequested: url => panel.linkRequested(url)
            }
            Column {
                id: homeClock
                readonly property string cardKey: "clock"
                transformOrigin: Item.TopLeft
                readonly property bool present: panel.showTime || panel.showDate
                objectName: "homeClock"
                onHeightChanged: homeTab.place()
                onPresentChanged: homeTab.place()
                visible: present
                spacing: 2
                Text {
                    objectName: "homeTime"
                    visible: panel.showTime
                    text: L.clockTime(panel.clock, panel.hour12)
                    color: palette.windowText
                    font.pixelSize: 40
                    font.weight: Font.Light
                    font.features: { "tnum": 1 }
                }
                Text {
                    objectName: "homeDate"
                    visible: panel.showDate
                    width: parent.width
                    text: Qt.formatDate(panel.clock, "dddd, d MMMM")
                    color: palette.placeholderText
                    font.pixelSize: 13
                    elide: Text.ElideRight
                }
            }
            HomeNotifications {
                id: homeNotifications
                readonly property string cardKey: "notifications"
                transformOrigin: Item.TopLeft
                readonly property bool present: !!shown && shown.length > 0
                objectName: "homeNotifications"
                onHeightChanged: homeTab.place()
                onPresentChanged: homeTab.place()
                items: panel.history !== null && panel.history.settings.save ? panel.history.items : []
                lastSeen: panel.history !== null ? panel.history.lastSeen : 0
                onOpenRequested: (id, entry, origin) => {
                    panel.history.markSeen(id)
                    if (entry)
                        panel.notificationClicked(entry, origin)
                }
            }

            // While rearranging, a handle over each card, so nothing on it is clicked.
            Repeater {
                model: panel.arranging ? L.HOME_KEYS.filter(k => k !== "|") : []
                delegate: Rectangle {
                    id: handle
                    required property string modelData
                    readonly property Item card: homeTab.cards[modelData]
                    readonly property bool held: homeTab.dragging === modelData
                    objectName: "homeHandle-" + modelData
                    visible: card.present
                    z: held ? 11 : 10
                    x: card.x - 8
                    y: card.y - 8
                    width: card.width * card.scale + 16
                    height: card.height * card.scale + 16
                    radius: 14
                    color: Qt.rgba(palette.windowText.r, palette.windowText.g, palette.windowText.b, held ? 0.12 : handleArea.containsMouse ? 0.08 : 0.03)
                    border.color: held ? palette.accent : palette.mid
                    border.width: 1
                    MouseArea {
                        id: handleArea
                        readonly property bool keySkip: true
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                        function at(mouse) { return mapToItem(homeTab, mouse.x, mouse.y) }
                        onPressed: mouse => homeTab.begin(handle.card, at(mouse))
                        onPositionChanged: mouse => { if (pressed) homeTab.follow(at(mouse)) }
                        onReleased: homeTab.end()
                        onCanceled: homeTab.end()
                    }
                }
            }
        }
        MusicPlayer {
            id: musicTab
            objectName: "musicPlayer"
            choices: panel.playerChoices
            onPicked: p => panel.playerPicked(p)
            coverHidden: panel.coverHidden
            lyrics: panel.lyrics
            showLyrics: panel.showLyrics
            onLyricsPicked: on => panel.lyricsPicked(on)
            soundApps: panel.sound !== null ? panel.sound.apps : []
            anchors.fill: parent
            visible: panel.tab === "music"
            player: panel.player
            clock: panel.songClock
            artUrl: panel.artUrl
            tint: panel.musicTint
            accentTint: panel.accentTint
            glowSide: panel.edgeSide
            glowTop: tabContent.anchors.topMargin
            glowBottom: panel.edgeBottom
            glowRadius: panel.edgeRadius
        }
        Loader {
            objectName: "mixerTab"
            anchors.fill: parent
            active: panel.tab === "mixer" && panel.sound !== null
            sourceComponent: Mixer {
                outputs: panel.sound.outputs
                inputs: panel.sound.inputs
                apps: panel.sound.apps
            }
        }
        Loader {
            id: clipboardTab
            objectName: "clipboardTab"
            anchors.fill: parent
            active: panel.tab === "clipboard" && panel.clipboard !== null
            sourceComponent: ClipboardTab {
                items: panel.clipboard.items
                onCopyRequested: id => panel.clipboard.copy(id)
                onPinRequested: (id, on) => panel.clipboard.pin(id, on)
                onRemoveRequested: id => {
                    const taken = panel.clipboard.take(id)
                    if (taken.item)
                        panel.offerUndo("Clipboard item deleted", () => panel.clipboard.restore(taken), () => panel.clipboard.discard(taken))
                }
                onClearRequested: panel.clipboard.clear()
            }
        }
        Loader {
            id: shelfLoader
            objectName: "shelfTab"
            anchors.fill: parent
            active: panel.tab === "shelf"
            sourceComponent: ShelfTab {
                files: panel.shelf
                onEdited: list => panel.shelf = list
            }
        }
        Loader {
            objectName: "linksTab"
            anchors.fill: parent
            active: panel.tab === "links"
            sourceComponent: QuickLinksTab {
                links: panel.links
                onOpenRequested: url => panel.linkRequested(url)
                onSettingsRequested: panel.settingsRequested()
            }
        }
        Loader {
            objectName: "colorTab"
            anchors.fill: parent
            active: panel.tab === "color"
            sourceComponent: ColorTab {
                colors: panel.colors
                onPickRequested: panel.colorPickRequested()
                onCopyRequested: text => panel.copyRequested(text)
            }
        }
        Loader {
            id: notesTab
            objectName: "notesTab"
            anchors.fill: parent
            active: panel.tab === "notes" && panel.notes !== null
            sourceComponent: NotesTab {
                hour12: panel.hour12
                notes: panel.notes.notes
                readNote: id => panel.notes.read(id)
                writeNote: (id, text) => panel.notes.write(id, text)
                newId: () => panel.notes.newId()
                onDeleteRequested: (id, text) => {
                    panel.notes.write(id, "")
                    panel.offerUndo("Note deleted", () => {
                        panel.notes.write(id, text)
                        if (notesTab.item)
                            notesTab.item.open(id)
                    })
                }
            }
        }
        Loader {
            objectName: "notificationsTab"
            anchors.fill: parent
            active: panel.tab === "notifications" && panel.history !== null
            sourceComponent: NotificationsTab {
                groups: panel.history.groups
                lastSeen: panel.history.lastSeen
                onOpenRequested: (id, entry, origin) => {
                    panel.history.markSeen(id)
                    if (entry)
                        panel.notificationClicked(entry, origin)
                }
                onRemoveRequested: id => panel.history.remove(id)
                onClearRequested: panel.history.clear()
            }
        }
        Loader {
            id: timerTab
            objectName: "timerTab"
            anchors.fill: parent
            active: panel.tab === "timer" && panel.timer !== null
            sourceComponent: TimerTab {
                timer: panel.timer
                hour12: panel.hour12
            }
        }
        Loader {
            objectName: "updatesTab"
            anchors.fill: parent
            active: panel.tab === "updates"
            sourceComponent: UpdatesTab {
                packages: panel.updatePackages
                onUpgradeRequested: panel.upgradeRequested()
            }
        }
        Loader {
            objectName: "devicesTab"
            anchors.fill: parent
            active: panel.tab === "devices"
            sourceComponent: DevicesTab {
                devices: panel.devices
                shownId: { const d = L.mainDevice(panel.devices, panel.mainDevice); return d ? d.id : "" }
                blocked: panel.receiverBlocked
                onMainPicked: id => panel.mainDevicePicked(id)
                onSettingPicked: (id, key, value) => panel.deviceSettingPicked(id, key, value)
            }
        }
        Loader {
            objectName: "systemTab"
            anchors.fill: parent
            active: panel.tab === "system"
            sourceComponent: SystemTab { stats: SystemStats }
        }
        Loader {
            id: todoTab
            objectName: "todoTab"
            anchors.fill: parent
            active: panel.tab === "todo" && panel.todos !== null
            sourceComponent: TodoList {
                items: panel.todos.items
                addItem: text => panel.todos.add(text)
                setDone: (id, done) => panel.todos.setDone(id, done)
                removeItem: id => {
                    const removed = panel.todos.remove(id)
                    if (removed.item)
                        panel.offerUndo("Task deleted", () => panel.todos.restore(removed))
                }
                clearDone: () => panel.todos.clearDone()
            }
        }
    }

    Rectangle {
        id: undoBar
        objectName: "undoBar"
        visible: opacity > 0
        opacity: panel.pendingUndo ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 150 } }
        z: 20
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 4
        width: undoRow.implicitWidth + 28
        height: 34
        radius: 17
        color: palette.button
        border.color: palette.dark
        Row {
            id: undoRow
            anchors.centerIn: parent
            spacing: 14
            Text {
                objectName: "undoText"
                anchors.verticalCenter: parent.verticalCenter
                text: panel.pendingUndo ? panel.pendingUndo.text : ""
                color: palette.windowText
                font.pixelSize: 12
            }
            Text {
                objectName: "undoButton"
                anchors.verticalCenter: parent.verticalCenter
                text: "Undo"
                color: undoArea.containsMouse ? Qt.lighter(palette.accent, 1.2) : palette.accent
                font.pixelSize: 12
                font.weight: Font.DemiBold
                MouseArea {
                    id: undoArea
                    anchors.fill: parent
                    anchors.margins: -8
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: panel.runUndo()
                }
            }
        }
    }

    Rectangle {
        id: arrangeBar
        objectName: "arrangeBar"
        visible: panel.arranging
        z: 21
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: arrangeRow.implicitWidth + 28
        height: 34
        radius: 17
        color: palette.button
        border.color: palette.dark
        // Clicks beside the words go nowhere.
        MouseArea { readonly property bool keySkip: true; anchors.fill: parent }
        Row {
            id: arrangeRow
            anchors.centerIn: parent
            spacing: 18
            Text {
                text: panel.tab === "home" ? "Drag tabs, buttons and cards to move them" : "Drag tabs and buttons to move them (Home's cards are on Home)"
                color: palette.windowText
                font.pixelSize: 12
            }
            BarWord { objectName: "arrangeReset"; text: "Reset"; onChosen: panel.resetOrder() }
            BarWord { objectName: "arrangeDone"; text: "Done"; onChosen: panel.arranging = false }
        }
    }
    component BarWord: Text {
        id: word
        signal chosen()
        color: wordArea.containsMouse ? Qt.lighter(palette.accent, 1.2) : palette.accent
        font.pixelSize: 12
        font.weight: Font.DemiBold
        MouseArea {
            id: wordArea
            anchors.fill: parent
            anchors.margins: -8
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: word.chosen()
        }
    }

    // Clicking anywhere else closes a list open from a button at the top.
    MouseArea {
        objectName: "menuCatcher"
        anchors.fill: parent
        visible: panel.menuShown
        z: 9
        onClicked: panel.closeMenus()
    }
}
