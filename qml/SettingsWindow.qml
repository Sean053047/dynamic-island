import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import QtQuick.Dialogs
import QtCore
import org.kde.kirigami as Kirigami
import Island
import "logic.js" as L

QQC.ApplicationWindow {
    id: win

    required property var prefs
    property var calendar: null
    // The country the weather is for, for the automatic holidays.
    property string placeCountry: ""
    // The AppConfig singleton; passed in so the window also loads without the C++ module (tests).
    property var appConfig: null
    // BlurSettings: KWin's blur strength. Passed in, like appConfig, so tests load without it.
    property var blur: null
    signal tourRequested()

    title: "Dynamic Island settings"
    width: 760
    height: 600
    minimumWidth: 620
    minimumHeight: 400
    // The island is a layer-shell surface, which can't parent a normal window.
    transientParent: null

    readonly property var calendarUrls: L.toList(prefs.calendar.icsUrls)
    readonly property var disabledUrls: L.toList(prefs.calendar.disabled)
    readonly property var hiddenTabs: L.toList(prefs.layout.hiddenTabs)
    // Notifications counts as gone while nothing is saved: its tab isn't there then.
    readonly property var shownTabs: L.shownTabs(prefs.layout.tabs, hiddenTabs, prefs.history.save)
    readonly property var hiddenButtons: L.toList(prefs.quickButtons.hidden)
    readonly property var lyricSourcesOff: L.toList(prefs.behaviour.lyricSourcesOff)
    readonly property var links: L.parseLinks(prefs.tools.links)
    readonly property var knownApps: L.parseKnownApps(prefs.history.known)
    readonly property var offApps: L.toList(prefs.history.off)
    readonly property var urgentApps: L.toList(prefs.fullScreen.urgent)

    function saveLinks(list) { prefs.tools.links = JSON.stringify(list) }
    function moved(list, from, to) {
        const out = list.slice()
        out.splice(to, 0, out.splice(from, 1)[0])
        return out
    }

    function toggled(list, item, on) {
        const rest = list.filter(x => x !== item)
        return on ? rest.concat([item]) : rest
    }

    property int page: 0

    // Search: matches the text of every label, switch, check box and button on the pages.
    property string query: ""
    // Filled when the query changes, not as a binding: the labels' text isn't bindable from here.
    property var results: []
    onQueryChanged: results = query.trim().length >= 2 ? searchFor(query) : []
    function searchFor(q) {
        const words = q.toLowerCase().trim().split(/\s+/)
        const out = []
        const seen = {}
        for (let i = 0; i < stack.children.length; ++i) {
            const pg = stack.children[i]
            collectText(pg, i, pg.title, words, out, seen)
        }
        return out.slice(0, 40)
    }
    function collectText(item, pageIndex, pageTitle, words, out, seen) {
        // Text fields hold what the user typed, not a setting's name.
        const editable = item.cursorPosition !== undefined
        if (!editable && typeof item.text === "string" && item.text.length > 1 && item.objectName !== "searchSkip") {
            const label = item.text.replace(/:$/, "").replace(/&/g, "")
            const hay = (label + " " + (item.note || "") + " " + pageTitle).toLowerCase()
            const key = pageIndex + "|" + label
            if (!seen[key] && label !== pageTitle && words.every(w => hay.includes(w))) {
                seen[key] = true
                out.push({ label: label, page: pageIndex, pageTitle: pageTitle, item: item })
            }
        }
        // What's in a menu, and the explanations, aren't on the page itself.
        for (const o of item.options || []) {
            const key = pageIndex + "|" + o.label
            const hay = (o.label + " " + (o.note || "") + " " + pageTitle).toLowerCase()
            if (!seen[key] && words.every(w => hay.includes(w))) {
                seen[key] = true
                out.push({ label: o.label, page: pageIndex, pageTitle: pageTitle, item: item })
            }
        }
        for (let c = 0; c < item.children.length; ++c)
            collectText(item.children[c], pageIndex, pageTitle, words, out, seen)
    }
    // Opens a result's page, scrolls it into view and flashes it.
    function reveal(r) {
        query = ""
        page = r.page
        const pg = stack.children[r.page]
        Qt.callLater(() => {
            const flick = pg.contentItem
            const p = r.item.mapToItem(flick.contentItem, 0, 0)
            flick.contentY = Math.max(0, Math.min(p.y - 40, flick.contentHeight - flick.height))
            const q = r.item.mapToItem(win.contentItem, 0, 0)
            flash.x = q.x - 6
            flash.y = q.y - 4
            flash.width = r.item.width + 12
            flash.height = r.item.height + 8
            flash.target = r.item
            flashAnim.restart()
        })
    }
    readonly property var pages: [
            { label: "Look", icon: "preferences-desktop-theme-global" },
            { label: "Behaviour", icon: "preferences-system-windows-behavior" },
            { label: "Alerts", icon: "preferences-desktop-notification" },
            { label: "When idle", icon: "preferences-desktop-screensaver" },
            { label: "Calendar", icon: "view-calendar" },
            { label: "Weather", icon: "weather-few-clouds" },
            { label: "Panel", icon: "tab-new" },
            { label: "Quick links", icon: "link" },
            { label: "General", icon: "preferences-system" }
    ]

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // One page per topic, so no single page turns into a long scroll.
        ColumnLayout {
            Layout.fillHeight: true
            Layout.preferredWidth: 190
            Layout.maximumWidth: 190
            spacing: 0
        Kirigami.SearchField {
            id: search
            objectName: "settingsSearch"
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.smallSpacing
            placeholderText: "Search settings"
            text: win.query
            onTextChanged: win.query = text
            Keys.onReturnPressed: if (win.results.length) win.reveal(win.results[0])
            Keys.onEscapePressed: win.query = ""
        }
        QQC.Label {
            objectName: "searchEmpty"
            visible: win.query.trim().length >= 2 && win.results.length === 0
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.largeSpacing
            text: "Nothing matches."
            opacity: 0.7
            wrapMode: Text.WordWrap
        }
        QQC.ScrollView {
            visible: win.results.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            ListView {
                objectName: "searchResults"
                model: win.results
                delegate: QQC.ItemDelegate {
                    required property var modelData
                    required property int index
                    objectName: "searchResult" + index
                    width: ListView.view.width
                    contentItem: Column {
                        QQC.Label {
                            width: parent.width
                            text: modelData.label
                            elide: Text.ElideRight
                        }
                        QQC.Label {
                            width: parent.width
                            text: modelData.pageTitle
                            font: Kirigami.Theme.smallFont
                            opacity: 0.7
                        }
                    }
                    onClicked: win.reveal(modelData)
                }
            }
        }
        QQC.ScrollView {
            visible: win.query.trim().length < 2
            Layout.fillWidth: true
            Layout.fillHeight: true
            ListView {
                topMargin: Kirigami.Units.smallSpacing
                model: win.pages
                delegate: QQC.ItemDelegate {
                    required property var modelData
                    required property int index
                    width: ListView.view.width
                    text: modelData.label
                    icon.name: modelData.icon
                    highlighted: win.page === index
                    onClicked: win.page = index
                }
            }
        }
        }
        Kirigami.Separator { Layout.fillHeight: true }
        StackLayout {
            id: stack
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: win.page
            Page {
                title: "Look"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    Choice {
                        objectName: "lookPicker"
                        Kirigami.FormData.label: "Style:"
                        options: [{ key: "notch", label: "Notch", note: "Joined to the top edge" }, { key: "pill", label: "Pill", note: "Floats a little below the edge" }]
                        value: win.prefs.style.look
                        onChosen: key => win.prefs.style.look = key
                    }
                    RowLayout {
                        Kirigami.FormData.label: "Accent colour:"
                        spacing: 8
                        Repeater {
                            model: ["#0a84ff", "#5e5ce6", "#bf5af2", "#ff375f", "#ff453a", "#ff9f0a", "#ffd60a", "#30d158", "#64d2ff", "#8e8e93"]
                            delegate: Rectangle {
                                required property string modelData
                                readonly property bool current: win.prefs.style.accent.toLowerCase() === modelData
                                width: 26
                                height: 26
                                radius: 13
                                color: modelData
                                border.width: current ? 3 : 0
                                border.color: Kirigami.Theme.textColor
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: win.prefs.style.accent = parent.modelData
                                }
                            }
                        }
                        QQC.Button {
                            text: "Custom…"
                            icon.name: "color-picker"
                            onClicked: accentDialog.open()
                        }
                    }
                    Check {
                        objectName: "coverTint"
                        text: "Tint with the cover"
                        note: "Music controls take the main colour of the song's cover"
                        checked: win.prefs.style.coverTint
                        onToggled: win.prefs.style.coverTint = checked
                    }
                    Choice {
                        objectName: "themePicker"
                        Kirigami.FormData.label: "Colours:"
                        options: [{ key: "dark", label: "Dark" }, { key: "light", label: "Light" }, { key: "system", label: "Follow Plasma", note: "Dark or light, as Plasma's colour scheme is" }]
                        value: win.prefs.style.theme
                        onChosen: key => win.prefs.style.theme = key
                    }
                    RowLayout {
                        Kirigami.FormData.label: "Island colour:"
                        spacing: 8
                        Repeater {
                            model: ["", "#000000", "#1c1c1e", "#0b1f33", "#1e1033", "#0f2a1d", "#2a1512", "#f2f2f7", "#fff4dc"]
                            delegate: Rectangle {
                                required property string modelData
                                required property int index
                                objectName: "islandColor" + index
                                readonly property bool current: (win.prefs.style.color || "").toLowerCase() === modelData
                                width: 26
                                height: 26
                                radius: 13
                                // The first one is the theme's own colour, shown half dark, half light.
                                color: modelData || "#000000"
                                border.width: current ? 3 : 1
                                border.color: current ? Kirigami.Theme.highlightColor : Kirigami.Theme.disabledTextColor
                                Rectangle {
                                    visible: parent.modelData === ""
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.rightMargin: parent.border.width
                                    width: parent.width / 2 - parent.border.width
                                    height: parent.height - 2 * parent.border.width
                                    radius: height / 2
                                    color: "#f2f2f7"
                                }
                                QQC.ToolTip.visible: swatchArea.containsMouse
                                QQC.ToolTip.text: modelData === "" ? "The theme's colour" : modelData
                                MouseArea {
                                    id: swatchArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: win.prefs.style.color = parent.modelData
                                }
                            }
                        }
                        QQC.Button {
                            objectName: "islandColorCustom"
                            text: "Custom…"
                            icon.name: "color-picker"
                            onClicked: islandColorDialog.open()
                        }
                    }
                    ColorDialog {
                        id: islandColorDialog
                        title: "Choose the island's colour"
                        selectedColor: win.prefs.style.color || "#000000"
                        onAccepted: win.prefs.style.color = selectedColor.toString().slice(0, 7)
                    }
                    SliderRow {
                        objectName: "islandOpacity"
                        Kirigami.FormData.label: "Opacity:"
                        from: 20; to: 100; suffix: "%"
                        value: L.islandOpacity(win.prefs.style.opacity, win.prefs.style.translucent)
                        onMoved: v => win.prefs.style.opacity = v
                    }
                    Check {
                        objectName: "translucent"
                        text: "Blur"
                        note: "Blurs what shows through. Needs an opacity below 100%"
                        enabled: L.islandOpacity(win.prefs.style.opacity, win.prefs.style.translucent) < 100
                        checked: win.prefs.style.translucent
                        onToggled: {
                            // Old configs have no opacity yet; keep the one they see instead of letting it follow this box.
                            if (win.prefs.style.opacity < 0)
                                win.prefs.style.opacity = L.islandOpacity(-1, win.prefs.style.translucent)
                            win.prefs.style.translucent = checked
                        }
                    }
                    SliderRow {
                        objectName: "blurStrength"
                        Kirigami.FormData.label: "Blur strength:"
                        visible: win.blur !== null
                        enabled: win.blur !== null && win.blur.effect !== "" && win.prefs.style.translucent
                        from: 1; to: 15; suffix: ""
                        value: win.blur ? win.blur.strength : 12
                        onMoved: v => win.blur.strength = v
                        note: "KWin has one blur strength for every window, so this changes the blur everywhere"
                              + (win.blur && win.blur.effect === "better_blur_dx" ? " (Better Blur DX's setting)" : "")
                    }
                    QQC.Label {
                        visible: win.blur !== null && win.blur.effect === ""
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                        text: "No blur effect is running in KWin."
                    }
                    Check {
                        objectName: "liveBars"
                        text: "Live level bars"
                        note: "The bars on the pill follow the sound"
                        checked: win.prefs.style.liveBars
                        onToggled: win.prefs.style.liveBars = checked
                    }
                    ColorDialog {
                        id: accentDialog
                        title: "Choose an accent colour"
                        selectedColor: win.prefs.style.accent
                        onAccepted: win.prefs.style.accent = selectedColor.toString()
                    }
                    Item { Kirigami.FormData.isSection: true }
                    SliderRow {
                        Kirigami.FormData.label: "Height:"
                        from: 24; to: 48; suffix: " px"
                        value: win.prefs.shape.height
                        onMoved: v => win.prefs.shape.height = v
                    }
                    SliderRow {
                        Kirigami.FormData.label: "Width when empty:"
                        from: 100; to: 320; suffix: " px"
                        value: win.prefs.shape.idleWidth
                        onMoved: v => win.prefs.shape.idleWidth = v
                    }
                    SliderRow {
                        Kirigami.FormData.label: "Width with music or timer:"
                        from: 160; to: 420; suffix: " px"
                        value: win.prefs.shape.compactWidth
                        onMoved: v => win.prefs.shape.compactWidth = v
                    }
                    SliderRow {
                        Kirigami.FormData.label: "Corner roundness:"
                        from: 0; to: 20; suffix: " px"
                        value: win.prefs.shape.radius
                        onMoved: v => win.prefs.shape.radius = v
                    }
                    SliderRow {
                        Kirigami.FormData.label: "Curves at the top:"
                        enabled: win.prefs.style.look === "notch"
                        from: 0; to: 16; suffix: " px"
                        value: win.prefs.shape.ears
                        onMoved: v => win.prefs.shape.ears = v
                    }
                    Item { Kirigami.FormData.isSection: true }
                    MultiChoice {
                        objectName: "homeClock"
                        Kirigami.FormData.label: "Clock on Home:"
                        options: [{ key: "time", label: "Time" }, { key: "date", label: "Date" }]
                        on: options.map(o => o.key).filter(k => win.prefs.panel[k])
                        onSwitched: (key, on) => win.prefs.panel[key] = on
                    }
                    Choice {
                        objectName: "hour12"
                        Kirigami.FormData.label: "Clock:"
                        options: [{ key: "24", label: "24-hour", note: "15:45" }, { key: "12", label: "12-hour", note: "3:45 PM" }]
                        value: win.prefs.panel.hour12 ? "12" : "24"
                        onChosen: key => win.prefs.panel.hour12 = key === "12"
                    }
                }
            }
            Page {
                title: "Behaviour"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    SliderRow {
                        Kirigami.FormData.label: "Switch music and timer every:"
                        from: 3; to: 30; suffix: " s"
                        value: win.prefs.behaviour.cycleSeconds
                        onMoved: v => win.prefs.behaviour.cycleSeconds = v
                    }
                    SliderRow {
                        Kirigami.FormData.label: "After a swipe, hold for:"
                        from: 5; to: 60; suffix: " s"
                        value: win.prefs.behaviour.swipeHoldSeconds
                        onMoved: v => win.prefs.behaviour.swipeHoldSeconds = v
                    }
                    SliderRow {
                        Kirigami.FormData.label: "Keep paused music for:"
                        from: 1; to: 60; suffix: " min"
                        value: win.prefs.behaviour.pausedMinutes
                        onMoved: v => win.prefs.behaviour.pausedMinutes = v
                    }
                    Check {
                        Kirigami.FormData.label: "Headphones:"
                        text: "Pause when unplugged"
                        note: "Pauses music when headphones or Bluetooth audio disconnect"
                        checked: win.prefs.behaviour.pauseOnUnplug
                        onToggled: win.prefs.behaviour.pauseOnUnplug = checked
                    }
                    Check {
                        Kirigami.FormData.label: "Missing song covers:"
                        text: "Look up on iTunes"
                        note: "Sends the artist and title to Apple"
                        checked: win.prefs.behaviour.coverLookup
                        onToggled: win.prefs.behaviour.coverLookup = checked
                    }
                    Check {
                        objectName: "lyricsSwitch"
                        Kirigami.FormData.label: "Lyrics:"
                        text: "Look up lyrics"
                        note: "Sends the song to the lyrics sources while lyrics are shown"
                        checked: win.prefs.behaviour.lyrics
                        onToggled: win.prefs.behaviour.lyrics = checked
                    }
                    MultiChoice {
                        objectName: "lyricsPlaces"
                        Kirigami.FormData.label: "Show lyrics on:"
                        enabled: win.prefs.behaviour.lyrics
                        options: [
                            { key: "musicLyrics", label: "Music tab", note: "Beside the player" },
                            { key: "pillLyrics", label: "Pill", note: "The line being sung, in place of the title" }
                        ]
                        on: options.map(o => o.key).filter(k => win.prefs.behaviour[k])
                        onSwitched: (key, on) => win.prefs.behaviour[key] = on
                    }
                    MultiChoice {
                        objectName: "lyricSources"
                        Kirigami.FormData.label: "Lyrics sources:"
                        enabled: win.prefs.behaviour.lyrics
                        options: L.lyricSources
                        on: options.map(o => o.key).filter(k => !win.lyricSourcesOff.includes(k))
                        onSwitched: (key, on) => win.prefs.behaviour.lyricSourcesOff = win.toggled(win.lyricSourcesOff, key, !on)
                    }
                    Check {
                        objectName: "preferTraditionalSwitch"
                        text: "Prefer traditional Chinese"
                        note: "When a source has the lyrics in both"
                        enabled: win.prefs.behaviour.lyrics
                        checked: win.prefs.behaviour.preferTraditional
                        onToggled: win.prefs.behaviour.preferTraditional = checked
                    }
                    Item { Kirigami.FormData.isSection: true }
                    Choice {
                        objectName: "screensPicker"
                        Kirigami.FormData.label: "Show on:"
                        options: [
                            { key: "primary", label: "Primary screen", note: "Follows the screen that Plasma has as primary" },
                            { key: "all", label: "All screens", note: "Alerts show on each; the panel is open on one at a time" }
                        ]
                        value: win.prefs.behaviour.allScreens ? "all" : "primary"
                        onChosen: key => win.prefs.behaviour.allScreens = key === "all"
                    }
                    Choice {
                        objectName: "visibilityPicker"
                        Kirigami.FormData.label: "Visibility:"
                        options: L.VISIBILITY
                        value: L.visibility(win.prefs.behaviour.visibility, win.prefs.behaviour.dodgeWindows)
                        onChosen: key => win.prefs.behaviour.visibility = key
                    }
                    SliderRow {
                        objectName: "peekSeconds"
                        Kirigami.FormData.label: "Show for a moment:"
                        from: 1; to: 15; suffix: " s"
                        value: win.prefs.behaviour.peekSeconds
                        onMoved: v => win.prefs.behaviour.peekSeconds = v
                        note: "How long Meta+N shows the island when it's folded away"
                    }
                    Choice {
                        objectName: "openPicker"
                        Kirigami.FormData.label: "Open the panel:"
                        options: [{ key: "click", label: "On click" }, { key: "hover", label: "On hover", note: "When the pointer rests on the island" }]
                        value: win.prefs.behaviour.openOnHover ? "hover" : "click"
                        onChosen: key => win.prefs.behaviour.openOnHover = key === "hover"
                    }
                }
            }
            Page {
                title: "Alerts"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    MultiChoice {
                        objectName: "alertKinds"
                        Kirigami.FormData.label: "Show:"
                        options: [
                            { key: "levels", label: "Volume and brightness", note: "Hides Plasma's box" },
                            { key: "notifications", label: "Notifications", note: "Hides Plasma's popups" },
                            { key: "privacy", label: "Microphone and camera", note: "While an app uses them" },
                            { key: "devices", label: "Bluetooth devices", note: "Connecting and disconnecting" },
                            { key: "meetings", label: "Meetings", note: "A Join button when one starts" },
                            { key: "power", label: "Charger", note: "Plugged in or out" },
                            { key: "jobs", label: "Downloads and file copies" },
                            { key: "internet", label: "Internet", note: "Down or back" },
                            { key: "disk", label: "Drive almost full" },
                            { key: "events", label: "Calendar events", note: "5 minutes before they start" },
                            { key: "quakes", label: "Earthquakes", note: "Felt near you (Indonesia, from BMKG)" },
                            { key: "vpn", label: "VPN", note: "Connecting or dropping" },
                            { key: "memory", label: "Memory almost full" },
                            { key: "heat", label: "Processor too hot" },
                            { key: "deviceLow", label: "Low device battery", note: "AirPods, a mouse or another device" }
                        ]
                        on: options.map(o => o.key).filter(k => win.prefs.show[k])
                        onSwitched: (key, on) => win.prefs.show[key] = on
                    }
                    QQC.TextField {
                        objectName: "lowLevels"
                        Kirigami.FormData.label: "Low battery at:"
                        enabled: win.prefs.show.deviceLow
                        placeholderText: "10, 5"
                        readonly property string note: "Percentages, with commas between them. Each is told once until the device is charged"
                        Tip { text: parent.note; shown: parent.hovered }
                        text: L.lowLevels(win.prefs.devices.lowLevels).join(", ")
                        onEditingFinished: {
                            const levels = L.lowLevels(text)
                            win.prefs.devices.lowLevels = levels.map(String)
                            text = Qt.binding(() => L.lowLevels(win.prefs.devices.lowLevels).join(", "))
                        }
                    }
                    Check {
                        objectName: "readDevices"
                        Kirigami.FormData.label: "Devices:"
                        text: "Read batteries"
                        note: "Of AirPods, and of what's on a Logi Bolt receiver"
                        checked: win.prefs.devices.read
                        onToggled: win.prefs.devices.read = checked
                    }

                    // What still comes in front of a full-screen game or film.
                    Item { Kirigami.FormData.isSection: true }
                    MultiChoice {
                        objectName: "overFullScreen"
                        Kirigami.FormData.label: "Over full-screen apps:"
                        options: [
                            { key: "levels", label: "Volume and brightness" },
                            { key: "jobs", label: "Downloads and file copies" },
                            { key: "privacy", label: "Microphone and camera" },
                            { key: "devices", label: "Bluetooth devices" },
                            { key: "power", label: "Charger" },
                            { key: "allNotifications", label: "All notifications", note: "Without this, only from the urgent apps below" }
                        ]
                        on: options.map(o => o.key).filter(k => win.prefs.fullScreen[k])
                        onSwitched: (key, on) => win.prefs.fullScreen[key] = on
                    }
                    ColumnLayout {
                        Kirigami.FormData.label: "Urgent apps:"
                        spacing: 0
                        QQC.Label {
                            visible: win.knownApps.length === 0
                            text: "Apps show up here once they send a notification."
                            opacity: 0.7
                        }
                        Repeater {
                            model: win.knownApps
                            delegate: RowLayout {
                                id: urgent
                                required property var modelData
                                QQC.CheckBox {
                                    id: urgentBox
                                    objectName: "urgentApp-" + urgent.modelData.key
                                    enabled: !win.prefs.fullScreen.allNotifications
                                    checked: win.urgentApps.includes(urgent.modelData.key)
                                    onToggled: win.prefs.fullScreen.urgent = win.toggled(win.urgentApps, urgent.modelData.key, checked)
                                }
                                Kirigami.Icon {
                                    enabled: urgentBox.enabled
                                    implicitWidth: Kirigami.Units.iconSizes.small
                                    implicitHeight: Kirigami.Units.iconSizes.small
                                    source: urgent.modelData.icon || "preferences-desktop-notification"
                                    fallback: "preferences-desktop-notification"
                                }
                                QQC.Label {
                                    enabled: urgentBox.enabled
                                    text: urgent.modelData.name
                                }
                            }
                        }
                    }

                    Item { Kirigami.FormData.isSection: true }
                    QQC.CheckBox {
                        objectName: "historySave"
                        Kirigami.FormData.label: "History:"
                        text: "Save notifications"
                        checked: win.prefs.history.save
                        onToggled: win.prefs.history.save = checked
                    }
                    QQC.ComboBox {
                        objectName: "historyDays"
                        Kirigami.FormData.label: "Keep them for:"
                        enabled: win.prefs.history.save
                        textRole: "label"
                        valueRole: "days"
                        readonly property var choices: [
                            { days: 1, label: "1 day" },
                            { days: 7, label: "7 days" },
                            { days: 30, label: "30 days" }
                        ]
                        model: choices
                        // indexOfValue() gives -1 before the model loads, so the index is found by hand.
                        currentIndex: Math.max(0, choices.findIndex(c => c.days === win.prefs.history.days))
                        onActivated: win.prefs.history.days = currentValue
                    }
                    // Switching a kind or an app off only stops new ones; what is saved stays.
                    Repeater {
                        model: [
                            { key: "system", label: "System" },
                            { key: "apps", label: "Apps" },
                            { key: "others", label: "Others" }
                        ]
                        delegate: ColumnLayout {
                            id: kind
                            required property var modelData
                            required property int index
                            Kirigami.FormData.label: index === 0 ? "Save from:" : ""
                            spacing: 0
                            QQC.CheckBox {
                                objectName: "historyKind-" + kind.modelData.key
                                text: kind.modelData.label
                                enabled: win.prefs.history.save
                                checked: win.prefs.history[kind.modelData.key]
                                onToggled: win.prefs.history[kind.modelData.key] = checked
                            }
                            Repeater {
                                model: win.knownApps.filter(a => a.kind === kind.modelData.key)
                                delegate: RowLayout {
                                    id: app
                                    required property var modelData
                                    Layout.leftMargin: Kirigami.Units.gridUnit * 1.5
                                    QQC.CheckBox {
                                        id: appBox
                                        objectName: "historyApp-" + app.modelData.key
                                        enabled: win.prefs.history.save && win.prefs.history[kind.modelData.key]
                                        checked: !win.offApps.includes(app.modelData.key)
                                        onToggled: win.prefs.history.off = win.toggled(win.offApps, app.modelData.key, !checked)
                                    }
                                    Kirigami.Icon {
                                        enabled: appBox.enabled
                                        implicitWidth: Kirigami.Units.iconSizes.small
                                        implicitHeight: Kirigami.Units.iconSizes.small
                                        source: app.modelData.icon || "preferences-desktop-notification"
                                        fallback: "preferences-desktop-notification"
                                    }
                                    QQC.Label {
                                        enabled: appBox.enabled
                                        text: app.modelData.name
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Page {
                title: "When idle"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    Choice {
                        objectName: "idlePicker"
                        Kirigami.FormData.label: "Show:"
                        options: [
                            { key: "glances", label: "Glances", note: "The next thing worth knowing" },
                            { key: "animation", label: "Animation", note: "One that's built in, or your own" },
                            { key: "nothing", label: "Nothing" }
                        ]
                        value: win.prefs.idle.mode
                        onChosen: key => win.prefs.idle.mode = key
                    }
                    MultiChoice {
                        objectName: "glances"
                        visible: win.prefs.idle.mode === "glances"
                        Kirigami.FormData.label: "Glances:"
                        options: [
                            { key: "events", label: "Events", note: "Starting in 30 minutes or less" },
                            { key: "battery", label: "Battery", note: "Warns at 15% or less" },
                            { key: "time", label: "Time" },
                            { key: "weather", label: "Weather" },
                            { key: "updates", label: "System updates", note: "How many are waiting" },
                            { key: "todo", label: "To-Do", note: "The next task on the list" }
                        ]
                        on: options.map(o => o.key).filter(k => win.prefs.idle[k])
                        onSwitched: (key, on) => win.prefs.idle[key] = on
                    }
                    QQC.ComboBox {
                        id: artPicker
                        visible: win.prefs.idle.mode === "animation"
                        Kirigami.FormData.label: "Animation:"
                        readonly property string current: win.prefs.idle.animation || "builtin:aurora"
                        textRole: "label"
                        valueRole: "key"
                        model: [
                            { key: "builtin:aurora", label: "Aurora" },
                            { key: "builtin:wave", label: "Wave" },
                            { key: "builtin:fireflies", label: "Fireflies" },
                            { key: "builtin:cat", label: "Cat" },
                            { key: "file", label: "My own GIF or WebP…" }
                        ]
                        currentIndex: current.startsWith("builtin:") ? Math.max(0, indexOfValue(current)) : 4
                        onActivated: {
                            if (currentValue === "file")
                                animationDialog.open()
                            else
                                win.prefs.idle.animation = currentValue
                        }
                    }
                    RowLayout {
                        visible: win.prefs.idle.mode === "animation" && !artPicker.current.startsWith("builtin:")
                        Kirigami.FormData.label: "File:"
                        QQC.Label {
                            Layout.maximumWidth: 200
                            elide: Text.ElideMiddle
                            text: decodeURIComponent(artPicker.current.split("/").pop())
                        }
                        QQC.Button {
                            text: "Change…"
                            icon.name: "document-open"
                            onClicked: animationDialog.open()
                        }
                    }
                    Check {
                        visible: win.prefs.idle.mode === "animation"
                        text: "Only play on hover"
                        note: "It moves while the pointer is on the island, and stands still otherwise"
                        checked: win.prefs.idle.animateOnHoverOnly
                        onToggled: win.prefs.idle.animateOnHoverOnly = checked
                    }
                    FileDialog {
                        id: animationDialog
                        title: "Choose an animation"
                        nameFilters: ["Animations (*.gif *.webp)"]
                        onAccepted: win.prefs.idle.animation = selectedFile.toString()
                        onRejected: artPicker.currentIndex = artPicker.current.startsWith("builtin:") ? artPicker.indexOfValue(artPicker.current) : 4
                    }
                }
            }
            Page {
                title: "Calendar"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    QQC.ComboBox {
                        objectName: "holidayCountry"
                        Kirigami.FormData.label: "Holidays and festivals:"
                        textRole: "label"
                        valueRole: "key"
                        readonly property string autoKey: L.holidayCountry("auto", Qt.locale().name, win.placeCountry)
                        model: [{ key: "auto", label: "Automatic" + (autoKey ? " (" + L.holidayLabel(autoKey) + ")" : "") }, { key: "", label: "None" }]
                               .concat(L.HOLIDAY_COUNTRIES.map(c => ({ key: c.key, label: c.label })))
                        currentIndex: Math.max(0, model.findIndex(m => m.key === win.prefs.calendar.holidays))
                        onActivated: win.prefs.calendar.holidays = currentValue
                    }
                    Check {
                        objectName: "observances"
                        text: "Include festivals"
                        note: "Festivals and religious days too, not only public holidays"
                        enabled: L.holidayCountry(win.prefs.calendar.holidays, Qt.locale().name, win.placeCountry) !== ""
                        checked: win.prefs.calendar.observances
                        onToggled: win.prefs.calendar.observances = checked
                    }
                    SliderRow {
                        Kirigami.FormData.label: "Check for changes every:"
                        from: 5; to: 120; suffix: " min"
                        value: win.prefs.calendar.refreshMinutes
                        onMoved: v => win.prefs.calendar.refreshMinutes = v
                    }
                    // One child for the whole list: rows added later would otherwise land at the end of the form.
                    ColumnLayout {
                        Kirigami.FormData.label: "Calendars:"
                        Kirigami.FormData.labelAlignment: Qt.AlignTop
                        QQC.Label {
                            visible: win.calendarUrls.length === 0
                            text: "None yet"
                            opacity: 0.7
                        }
                        Repeater {
                            model: win.calendarUrls
                            delegate: RowLayout {
                                required property string modelData
                                QQC.Switch {
                                    text: L.calendarLabel(modelData)
                                    checked: !win.disabledUrls.includes(modelData)
                                    onToggled: win.prefs.calendar.disabled = win.toggled(win.disabledUrls, modelData, !checked)
                                }
                                QQC.ToolButton {
                                    icon.name: "edit-delete-remove"
                                    text: "Remove"
                                    display: QQC.AbstractButton.IconOnly
                                    QQC.ToolTip.text: text
                                    QQC.ToolTip.visible: hovered
                                    onClicked: {
                                        win.prefs.calendar.icsUrls = win.calendarUrls.filter(u => u !== modelData)
                                        win.prefs.calendar.disabled = win.disabledUrls.filter(u => u !== modelData)
                                    }
                                }
                            }
                        }
                    }
                    RowLayout {
                        Kirigami.FormData.label: "Add a calendar:"
                        QQC.TextField {
                            id: newUrl
                            Layout.preferredWidth: 240
                            // It's a secret link, so keep it off the screen.
                            echoMode: TextInput.Password
                            placeholderText: "Secret address in iCal format"
                            readonly property string note: "Google Calendar → Settings → your calendar → Integrate calendar → Secret address in iCal format"
                            Tip { text: parent.note; shown: parent.hovered }
                            onAccepted: addButton.clicked()
                        }
                        QQC.Button {
                            id: addButton
                            text: "Add"
                            enabled: /^https?:\/\//.test(newUrl.text.trim()) && !win.calendarUrls.includes(newUrl.text.trim())
                            onClicked: {
                                win.prefs.calendar.icsUrls = win.calendarUrls.concat([newUrl.text.trim()])
                                newUrl.clear()
                            }
                        }
                    }
                    RowLayout {
                        visible: win.calendar !== null && win.calendarUrls.length > 0
                        QQC.Button {
                            text: "Refresh now"
                            icon.name: "view-refresh"
                            onClicked: win.calendar.refresh()
                        }
                        QQC.Label {
                            opacity: 0.7
                            text: !win.calendar || !win.calendar.loaded ? ""
                                : win.calendar.ok ? "Updated " + L.clockTime(win.calendar.lastSuccess, win.prefs.panel.hour12)
                                : "Couldn't reach the calendar"
                        }
                    }
                }
            }
            Page {
                title: "Weather"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    Choice {
                        id: placePicker
                        objectName: "placePicker"
                        // Picked, but no city found yet.
                        property bool choosing: false
                        Kirigami.FormData.label: "Location:"
                        options: [
                            { key: "device", label: "Location service", note: "The system's, more exact than your IP address, which is used when it finds nothing. It may send nearby Wi-Fi networks to its location provider" },
                            { key: "ip", label: "IP address", note: "Roughly where your internet connection is" },
                            { key: "city", label: "A city I choose" }
                        ]
                        value: choosing || win.prefs.weather.city !== "" ? "city" : win.prefs.weather.deviceLocation ? "device" : "ip"
                        onChosen: key => {
                            choosing = key === "city"
                            if (choosing)
                                return
                            win.prefs.weather.deviceLocation = key === "device"
                            win.prefs.weather.city = ""
                        }
                    }
                    RowLayout {
                        Kirigami.FormData.label: "City:"
                        visible: placePicker.value === "city"
                        QQC.TextField {
                            id: cityField
                            Layout.preferredWidth: 200
                            placeholderText: win.prefs.weather.city || "City name"
                            onAccepted: findButton.clicked()
                        }
                        QQC.Button {
                            id: findButton
                            text: "Find"
                            enabled: cityField.text.trim() !== ""
                            onClicked: win.findCity(cityField.text.trim())
                        }
                    }
                    QQC.Label {
                        id: cityStatus
                        visible: placePicker.value === "city" && text !== ""
                        opacity: 0.7
                    }
                    Choice {
                        objectName: "unitPicker"
                        Kirigami.FormData.label: "Temperature:"
                        options: [{ key: "c", label: "Celsius (°C)" }, { key: "f", label: "Fahrenheit (°F)" }]
                        value: win.prefs.weather.fahrenheit ? "f" : "c"
                        onChosen: key => win.prefs.weather.fahrenheit = key === "f"
                    }
                }
            }
            Page {
                title: "Panel"
                RowLayout {
                    Layout.leftMargin: Kirigami.Units.largeSpacing * 3
                    Layout.rightMargin: Kirigami.Units.largeSpacing * 3
                    spacing: Kirigami.Units.gridUnit * 3
                    ColumnLayout {
                        Layout.alignment: Qt.AlignTop
                        Kirigami.Heading {
                            text: "Tabs"
                            level: 4
                            readonly property string note: "Hold down a tab in the panel to change their order. One you turn off keeps its content, and still opens when something needs it: a file dropped on the island, or the clipboard shortcut"
                            HoverHandler { id: tabsHover }
                            Tip { text: parent.note; shown: tabsHover.hovered }
                        }
                        Repeater {
                            model: L.TAB_KEYS.filter(k => k !== "divider")
                            delegate: QQC.CheckBox {
                                required property string modelData
                                objectName: "showTab_" + modelData
                                text: L.TAB_NAMES[modelData]
                                checked: !win.hiddenTabs.includes(modelData)
                                // The last one stays: the panel always has a tab.
                                enabled: !(win.shownTabs.length === 1 && win.shownTabs[0] === modelData)
                                onToggled: win.prefs.layout.hiddenTabs = win.toggled(win.hiddenTabs, modelData, !checked)
                            }
                        }
                    }
                    ColumnLayout {
                        Layout.alignment: Qt.AlignTop
                        Kirigami.Heading {
                            text: "Quick buttons"
                            level: 4
                            readonly property string note: "Hold one down in the panel to change their order"
                            HoverHandler { id: buttonsHover }
                            Tip { text: parent.note; shown: buttonsHover.hovered }
                        }
                        Repeater {
                            model: [
                                { key: "battery", label: "Battery" },
                                { key: "device", label: "Device battery", note: "Of a connected device" },
                                { key: "volume", label: "Volume" },
                                { key: "wifi", label: "Wi-Fi" },
                                { key: "bluetooth", label: "Bluetooth" },
                                { key: "dnd", label: "Do not disturb" },
                                { key: "awake", label: "Keep screen awake" },
                                { key: "screenshot", label: "Screenshot" },
                                { key: "lock", label: "Lock screen" }
                            ]
                            delegate: Check {
                                required property var modelData
                                objectName: "showButton_" + modelData.key
                                text: modelData.label
                                note: modelData.note || ""
                                checked: !win.hiddenButtons.includes(modelData.key)
                                onToggled: win.prefs.quickButtons.hidden = win.toggled(win.hiddenButtons, modelData.key, !checked)
                            }
                        }
                    }
                }
            }
            Page {
                title: "Quick links"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    // One child for the whole list: rows added later would otherwise land at the end of the form.
                    ColumnLayout {
                        Kirigami.FormData.label: "Links:"
                        Kirigami.FormData.labelAlignment: Qt.AlignTop
                        QQC.Label {
                            visible: win.links.length === 0
                            text: "None yet"
                            opacity: 0.7
                        }
                        Repeater {
                            model: win.links
                            delegate: RowLayout {
                                required property var modelData
                                required property int index
                                QQC.Label {
                                    Layout.preferredWidth: 220
                                    elide: Text.ElideRight
                                    text: (modelData.name || L.linkName(modelData.url)) + "  ·  " + L.linkName(modelData.url)
                                }
                                QQC.ToolButton {
                                    icon.name: "go-up"
                                    text: "Move up"
                                    display: QQC.AbstractButton.IconOnly
                                    enabled: index > 0
                                    QQC.ToolTip.text: text
                                    QQC.ToolTip.visible: hovered
                                    onClicked: win.saveLinks(win.moved(win.links, index, index - 1))
                                }
                                QQC.ToolButton {
                                    icon.name: "edit-delete-remove"
                                    text: "Remove"
                                    display: QQC.AbstractButton.IconOnly
                                    QQC.ToolTip.text: text
                                    QQC.ToolTip.visible: hovered
                                    onClicked: win.saveLinks(win.links.filter((_, i) => i !== index))
                                }
                            }
                        }
                    }
                    QQC.TextField {
                        id: linkAddress
                        Kirigami.FormData.label: "Add a link:"
                        Layout.preferredWidth: 280
                        placeholderText: "Site or folder, e.g. ~/Documents"
                        readonly property string note: "Opens from the panel's Quick links tab"
                        Tip { text: parent.note; shown: parent.hovered }
                        onAccepted: addLink.clicked()
                    }
                    RowLayout {
                        QQC.TextField {
                            id: linkName
                            Layout.preferredWidth: 200
                            placeholderText: "Name (optional)"
                            onAccepted: addLink.clicked()
                        }
                        QQC.Button {
                            id: addLink
                            text: "Add"
                            icon.name: "list-add"
                            enabled: linkAddress.text.trim() !== ""
                            onClicked: {
                                const url = L.linkUrl(linkAddress.text, StandardPaths.writableLocation(StandardPaths.HomeLocation).toString())
                                win.saveLinks(win.links.concat([{ name: linkName.text.trim(), url: url }]))
                                linkAddress.clear()
                                linkName.clear()
                            }
                        }
                    }
                }
            }
            Page {
                title: "General"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    QQC.Switch {
                        Kirigami.FormData.label: "Start at login:"
                        enabled: win.appConfig !== null
                        checked: win.appConfig ? win.appConfig.autostart : false
                        onToggled: if (win.appConfig) win.appConfig.autostart = checked
                    }
                    QQC.Button {
                        objectName: "tourAgain"
                        Kirigami.FormData.label: "Getting started:"
                        text: "Show the tour again"
                        icon.name: "help-hint"
                        onClicked: win.tourRequested()
                    }
                    QQC.Button {
                        text: "Reset to defaults"
                        readonly property string note: "Your calendars and animation file are kept"
                        Tip { text: parent.note; shown: parent.hovered }
                        icon.name: "edit-reset"
                        onClicked: win.prefs.reset()
                    }
                }
            }
        }
    }

    function findCity(name) {
        cityStatus.text = "Looking…"
        const xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return
            let hit = null
            try {
                const results = JSON.parse(xhr.responseText).results
                hit = results && results.length ? results[0] : null
            } catch (e) {}
            if (xhr.status !== 200 || !hit) {
                cityStatus.text = xhr.status === 200 ? "No city found with that name" : "Couldn't search right now"
                return
            }
            win.prefs.weather.latitude = hit.latitude
            win.prefs.weather.longitude = hit.longitude
            win.prefs.weather.country = hit.country_code || ""
            win.prefs.weather.city = hit.name
            cityStatus.text = "Using " + hit.name + (hit.country ? ", " + hit.country : "")
            cityField.clear()
        }
        xhr.open("GET", "https://geocoding-api.open-meteo.com/v1/search?count=1&name=" + encodeURIComponent(name))
        xhr.send()
    }

    // The setting a search result led to, flashed for a moment.
    Rectangle {
        id: flash
        property var target: null
        parent: win.contentItem
        z: 100
        radius: 6
        color: "transparent"
        border.color: Kirigami.Theme.highlightColor
        border.width: 2
        opacity: 0
        SequentialAnimation {
            id: flashAnim
            NumberAnimation { target: flash; property: "opacity"; to: 1; duration: 120 }
            PauseAnimation { duration: 900 }
            NumberAnimation { target: flash; property: "opacity"; to: 0; duration: 400 }
        }
    }

    component Page: QQC.ScrollView {
        id: pageView
        property string title
        default property alias content: column.data
        contentWidth: availableWidth
        ColumnLayout {
            id: column
            width: pageView.availableWidth
            spacing: Kirigami.Units.largeSpacing
            Kirigami.Heading {
                Layout.topMargin: Kirigami.Units.largeSpacing * 2
                Layout.leftMargin: Kirigami.Units.largeSpacing * 3
                text: pageView.title
                level: 2
            }
        }
    }

    component SliderRow: RowLayout {
        id: row
        property int from
        property int to
        property int value
        property string suffix
        property string note: ""
        signal moved(int v)
        HoverHandler { id: rowHover }
        Tip { text: row.note; shown: rowHover.hovered }
        QQC.Slider {
            Layout.preferredWidth: 200
            from: row.from
            to: row.to
            stepSize: 1
            value: row.value
            onMoved: row.moved(Math.round(value))
        }
        QQC.Label {
            text: row.value + row.suffix
            Layout.minimumWidth: 60
        }
    }

    // An explanation that pops up while its setting is pointed at: under it, or beside an option in
    // an open menu, so it doesn't cover the other options.
    component Tip: QQC.ToolTip {
        id: tip
        property bool shown: false
        property bool beside: false
        delay: 350
        visible: shown && text !== ""
        x: 0
        y: beside ? (parent.height - height) / 2 : parent.height + 4
        onAboutToShow: if (beside) {
            const right = parent.mapToItem(win.contentItem, parent.width, 0).x
            x = right + 14 + implicitWidth < win.width ? parent.width + 10 : -implicitWidth - 10
        }
        contentItem: QQC.Label {
            text: tip.text
            wrapMode: Text.WordWrap
            width: Math.min(implicitWidth, 260)
            Component.onCompleted: tip.contentWidth = Qt.binding(() => Math.min(metrics.advanceWidth + 2, 260))
            TextMetrics { id: metrics; font: tip.font; text: tip.text }
        }
    }

    component Check: QQC.CheckBox {
        id: check
        property string note: ""
        Tip { text: check.note; shown: check.hovered }
    }

    // One of several, from a menu. options: [{ key, label, note }].
    component Choice: QQC.ComboBox {
        id: choice
        property var options: []
        property string value
        readonly property string note: currentIndex >= 0 && options[currentIndex] ? options[currentIndex].note || "" : ""
        signal chosen(string key)
        Layout.preferredWidth: 230
        // Scrolling the page past it mustn't change it.
        wheelEnabled: false
        textRole: "label"
        valueRole: "key"
        model: options
        currentIndex: Math.max(0, options.findIndex(o => o.key === value))
        onActivated: index => chosen(options[index].key)
        Tip { text: choice.note; shown: choice.hovered && !choice.popup.visible }
        delegate: QQC.ItemDelegate {
            id: option
            required property var modelData
            required property int index
            objectName: "option_" + modelData.key
            width: ListView.view ? ListView.view.width : implicitWidth
            text: modelData.label
            highlighted: choice.highlightedIndex === index
            Tip { beside: true; text: option.modelData.note || ""; shown: option.highlighted && choice.popup.visible }
        }
    }

    // Any of several, from a menu that stays open while they're ticked. on: the keys that are.
    component MultiChoice: QQC.ComboBox {
        id: multi
        property var options: []
        property var on: []
        signal switched(string key, bool on)
        Layout.preferredWidth: 230
        wheelEnabled: false
        model: [""]
        displayText: {
            const names = options.filter(o => on.includes(o.key)).map(o => o.label)
            return names.length === 0 ? "None" : names.length === options.length ? "All"
                 : names.length <= 2 && names.join(", ").length <= 26 ? names.join(", ") : names.length + " of " + options.length
        }
        popup: QQC.Popup {
            y: multi.height
            width: multi.width
            margins: 8
            padding: 6
            focus: true
            closePolicy: QQC.Popup.CloseOnEscape | QQC.Popup.CloseOnPressOutsideParent
            implicitHeight: Math.min(list.implicitHeight + topPadding + bottomPadding, win.height - 40)
            onOpened: if (boxes.count) boxes.itemAt(0).forceActiveFocus()
            contentItem: Flickable {
                clip: true
                contentHeight: list.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                QQC.ScrollBar.vertical: QQC.ScrollBar {}
                Column {
                    id: list
                    width: parent.width
                    Repeater {
                        id: boxes
                        model: multi.options
                        delegate: QQC.CheckBox {
                            id: box
                            required property var modelData
                            required property int index
                            objectName: "option_" + modelData.key
                            width: list.width
                            text: modelData.label
                            checked: multi.on.includes(modelData.key)
                            onToggled: multi.switched(modelData.key, checked)
                            Keys.onUpPressed: if (index > 0) boxes.itemAt(index - 1).forceActiveFocus(Qt.TabFocusReason)
                            Keys.onDownPressed: if (index < boxes.count - 1) boxes.itemAt(index + 1).forceActiveFocus(Qt.TabFocusReason)
                            Tip { beside: true; text: box.modelData.note || ""; shown: (box.hovered || box.visualFocus) && multi.popup.visible }
                        }
                    }
                }
            }
        }
    }
}
