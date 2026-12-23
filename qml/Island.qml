import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Shapes
import org.kde.kirigami as Kirigami
import "logic.js" as L
import "weather.js" as W

Item {
    id: island

    property var player: null
    // The position to show, counted on between the player's own updates.
    readonly property real livePosition: clock.value
    readonly property LivePosition songClock: clock
    LivePosition { id: clock; player: island.player; active: island.mode === "peek" || island.mode === "open" || (island.wantsLyrics && !island.unseen) }
    // Players to pick from in the Music tab (PlayerSource.choices), and the pick.
    property var playerChoices: []
    signal playerPicked(var p)
    // The player's cover as PlayerSource holds it; player.artUrl itself can blink out.
    property string artUrl: ""
    // The cover's colour (CoverColor), when there is one; music controls use musicTint.
    // Theme: light or dark colours for everything inside, and a see-through fill KWin blurs behind.
    property bool lightTheme: false
    // A background colour of the user's own (transparent for the theme's), how opaque the island
    // is (0..1), and whether KWin blurs what shows through.
    property color customColor: "transparent"
    property real fillOpacity: 1
    property bool blurBehind: false
    readonly property bool translucent: fillOpacity < 0.999
    readonly property var theme: L.themeColors(lightTheme, customColor.a > 0 ? customColor : "")
    // Dark text on a custom colour counts as the light look (it gets the faint edge too).
    readonly property bool lightLook: customColor.a > 0 ? theme.light === true : lightTheme
    palette.window: theme.window
    palette.windowText: theme.windowText
    palette.text: theme.text
    palette.placeholderText: theme.placeholderText
    palette.mid: theme.mid
    palette.base: theme.base
    palette.alternateBase: theme.alternateBase
    palette.button: theme.button
    palette.dark: theme.dark
    palette.brightText: theme.brightText
    // What the window's blur should cover: the island's shape while it's visible.
    readonly property real blurRadius: notch.r
    // The top corners, round on a pill only, and the notch's curves out to the screen edge.
    readonly property real blurTopRadius: notch.topR
    readonly property real blurEar: notch.ear
    // Folded away completely: nothing on the pill can be seen, so nothing on it moves. An animation
    // running there still has every frame drawn, and costs as much as a visible one.
    readonly property bool unseen: tucked && height < 0.5
    // The speakers' level (0..1) for the bars, or -1; wantsLevel says when it's needed.
    property real audioLevel: -1
    readonly property bool wantsLevel: playing && !unseen && mode === "compact" && activity === "music"
    // The current lyric line takes the title's place on the pill. wantsLyrics says when lyrics
    // are worth asking for; LyricsSource does the asking (and only then).
    property bool pillLyrics: true
    // The lyrics box on the Music tab, and its button there.
    property bool musicLyrics: true
    signal musicLyricsPicked(bool on)
    readonly property bool wantsLyrics: pillLyrics && playing && mode === "compact" && activity === "music"
    readonly property bool showsLyricLine: wantsLyrics && lyrics !== null && lyrics.state === "synced"
    readonly property string pillLyric: showsLyricLine ? L.lyricTextAt(lyrics.lines, clock.value / 1000) : ""
    // The line's own width, so the pill can grow to fit it rather than scroll it.
    TextMetrics {
        id: lyricMetrics
        font.pixelSize: 12
        font.weight: Font.DemiBold
        text: island.pillLyric
    }
    // The width the compact pill needs for the line, and the most it may take on the screen.
    // 8 + 18 for the cover, 8 either side of the words, 18 for the bars and 10 at the edge.
    readonly property int compactPillWidth: {
        if (!showsLyricLine)
            return compactWidth
        const room = Math.ceil(lyricMetrics.advanceWidth) + 8 + 18 + 8 + 8 + 18 + 10 + 4
        if (room <= compactWidth)
            return compactWidth
        // A line that needs a wider pill gets a little air on either side of it.
        const most = Math.max(compactWidth, (parent ? parent.width : 900) - 20 - indicatorWidth)
        return Math.min(room + 24, most)
    }
    property bool coverTinted: false
    property color coverTint: "transparent"
    readonly property color musicTint: coverTinted ? coverTint : palette.accent
    Behavior on coverTint { ColorAnimation { duration: 400 } }
    property var timer: null
    property var weather: null
    property var calendar: null
    property var sound: null
    property var clipboard: null
    property var notes: null
    property var todos: null
    property var lyrics: null
    // Holiday calendar (CalendarSource) for the panel's calendar and Up next.
    property var holidays: null
    property bool observances: true
    // Ticks a task off from the idle pill.
    signal todoDone(string id)
    // NotificationHistory for the Notifications tab, and its new count for the tab's badge.
    property var history: null
    property int newNotifications: 0
    // The amber chip only joins the glances: an animation or an empty pill stays as it is.
    readonly property bool showHistoryChip: mode === "idle" && idleMode === "glances" && newNotifications > 0
    readonly property real historyChipWidth: showHistoryChip ? historyChip.width + 8 : 0
    signal notificationsLeft()
    // The clipboard and notes tabs need typing; the rest of the time the island never takes the keyboard.
    readonly property bool wantsKeyboard: open && panelLoader.item !== null
    property bool systemControls: true
    property bool open: false
    readonly property bool hovered: hover.hovered
    // Not named `state`: Item already has a `state` property.
    readonly property bool timerActive: timer !== null && (timer.running || timer.paused)
    readonly property var activities: L.activities(island.playing, timerActive, jobs.count > 0)
    property int current: 0
    readonly property string activity: activities.length > 0 ? activities[current % activities.length] : ""
    property int cycleInterval: 6000
    property int swipeHold: 15000
    property int idleWidth: 180
    property int compactWidth: 260
    property int barHeight: 32
    property int cornerRadius: 12
    property int earSize: 8
    // Floating capsule instead of a notch joined to the top edge.
    property bool pill: false
    // Follows the notch/pill morph, so the gap from the screen edge opens with it.
    readonly property real pillAmount: notch.p
    property bool openOnHover: false
    property var quickHidden: []
    // The user's order of the tabs, quick buttons and Home cards (Prefs.layout).
    property var tabOrder: []
    // The tabs switched off in Settings.
    property var hiddenTabs: []
    property var buttonOrder: []
    property var homeOrder: []
    // Dragged into another order: what is "tabs", "buttons" or "home".
    signal arranged(string what, var order)
    // Running jobs as JobsModel.summary gives them: { shown, count, percent }.
    property var jobs: ({ shown: [], count: 0, percent: 0 })
    // At most 4 rows when pointed at; past that, 3 rows and a "+N more" row.
    readonly property int jobRows: Math.min(jobs.count, 4)
    property bool panelTime: true
    property bool panelDate: true
    property bool hour12: false
    property var now: () => new Date()
    property int battery: -1
    property bool charging: false
    // For the battery ring's tooltip.
    property string batteryState: ""
    property int batteryMinutes: -1
    // "glances", "animation" or "nothing".
    property string idleMode: "glances"
    property var glances: ({ events: true, battery: true, time: true, weather: true, updates: false, todo: true })
    // Repo packages waiting for an update; -1 while unknown. updatePackages lists them.
    property int updates: -1
    property var updatePackages: []
    // Every wireless device connected (L.deviceList), the one on the quick button, and whether a
    // Logi Bolt receiver may not be read yet.
    property var devices: []
    property string mainDevice: ""
    property bool receiverBlocked: false
    signal mainDevicePicked(string id)
    signal deviceSettingPicked(string id, string key, int value)
    // The Devices tab is showing: worth asking for fresh numbers.
    readonly property bool devicesWatched: panelLoader.item !== null && panelLoader.item.tab === "devices"
    signal upgradeRequested()
    // A file URL, or "builtin:<name>" for one of IdleArt's animations.
    property string idleAnimation: "builtin:aurora"
    property bool animateOnHoverOnly: true
    // Nobody is using the computer, so nobody is watching the animation.
    property bool userIdle: false
    property int glanceTick: 0
    readonly property var glance: {
        // Read only so refreshGlance() re-evaluates this binding.
        glanceTick
        const next = calendar && calendar.upNext ? calendar.upNext(1) : []
        return L.idleGlance({
            now: now(), hour12: hour12, show: glances, event: next.length ? next[0] : null,
            battery: battery, charging: charging,
            temperature: weather ? weather.temperature : NaN, updates: updates, devices: devices,
            todo: todos && todos.nextOpen && todos.nextOpen.id ? todos.nextOpen : null
        })
    }
    function refreshGlance() { glanceTick++ }
    signal settingsRequested()
    // Bring the app forward (its window showing the site, for a browser), starting it if it isn't open.
    signal notificationClicked(string desktopEntry, string origin)
    // First-run tour: a card per step of L.TOUR, until finished or skipped.
    property bool tourActive: false
    property int tourStep: 0
    signal tourFinished()
    function startTour() {
        open = false
        menuOpen = false
        tourStep = 0
        tourActive = true
    }
    function nextTourStep() {
        if (tourStep + 1 < L.TOUR.length) {
            tourStep++
        } else {
            tourActive = false
            tourFinished()
        }
    }
    function skipTour() {
        tourActive = false
        tourFinished()
    }

    // Right-click menu. Its timer rows start the timer here; the rest go out as menuAction(key).
    property bool menuOpen: false
    property bool dnd: false
    // Folded into a sliver at the top edge, like behind a full-screen app, until shown again.
    property bool hiddenByUser: false
    readonly property var menuRows: L.pillMenu({ dnd: dnd, hidden: hiddenByUser })
    signal menuAction(string key)
    // For `--trace`: a press on the pill, and the panel finished building.
    signal pressedForTrace()
    signal panelReady()
    function pickMenu(key, minutes) {
        menuOpen = false
        if (key === "timers") {
            if (timer)
                timer.start(minutes)
            return
        }
        menuAction(key)
    }
    // One of a notification's own actions: a button on its alert, or "default" for a click on it.
    signal notificationAction(int serverId, string key, string desktopEntry, string origin)
    // Scrolling up or down over the closed pill: steps of 5% speaker volume, positive is louder.
    signal volumeStep(int steps)
    signal linkRequested(string url)
    signal diskUsageRequested()

    // A short alert (volume, notification, device, charger, colour) that takes over the closed pill.
    property var alert: null
    function showAlert(a, ms) {
        sliverWidth = L.alertSize(a.kind, barHeight, cornerRadius, a).w * 0.4
        alert = a
        alertTimer.interval = ms
        alertTimer.restart()
    }
    // Using another window folds the panel back (focusLeft), wherever it was opened from. Not when it's
    // pinned, nor on the Shelf tab: picking up a file to put there is using another window.
    property bool pinned: false
    signal pinPicked(bool on)
    property real openedAt: 0
    function focusLeft() {
        keyboardAway = true
        // Right after it opened, that's KWin settling who has the keyboard, not the user.
        if (open && !pinned && Date.now() - openedAt > 300 && !(panelLoader.item && panelLoader.item.tab === "shelf"))
            open = false
    }
    // Files dragged onto the island open its shelf to drop them in. Dragged off again, it closes.
    // edgeDrag: they're on the strip at the top edge (set by the window, which owns it).
    property bool edgeDrag: false
    property bool openedByDrag: false
    readonly property bool dragOver: edgeDrag || islandDrop.containsDrag || (panelLoader.item !== null && panelLoader.item.dragOver)
    Timer {
        // A drag passing by doesn't open it.
        interval: 150
        running: island.dragOver && (!island.open || (panelLoader.item !== null && panelLoader.item.tab !== "shelf"))
        onTriggered: {
            if (island.open) {
                panelLoader.item.tab = "shelf"
                return
            }
            island.requestedTab = "shelf"
            island.open = true
            island.openedByDrag = true
        }
    }
    Timer {
        interval: 700
        running: island.openedByDrag && !island.dragOver && !island.pinned
        onTriggered: island.open = false
    }
    property bool openedByKeyboard: false
    // Opened with a click on the pill: the keyboard works at once too (← → switch tabs). Not when
    // it opens on hover, which mustn't take the keyboard from the app being typed in.
    property bool openedByClick: false
    readonly property bool keyboardExclusive: !keyboardAway && (openedByKeyboard || openedByClick
                                              || (panelLoader.item !== null && panelLoader.item.grabsKeyboard === true))
    // Another app was clicked into: it has the keyboard until the panel is clicked again.
    property bool keyboardAway: false
    // Opens straight to a tab from a shortcut (clipboard history), or closes when it's showing.
    function openTabFromKeyboard(tab) {
        if (open && panelLoader.item && panelLoader.item.tab === tab) {
            open = false
            return
        }
        openedByKeyboard = true
        requestedTab = tab
        if (open && panelLoader.item)
            panelLoader.item.tab = tab
        open = true
        if (panelLoader.item)
            panelLoader.item.focusTab()
    }
    // Meta+N, or the pointer at the top edge: the pill (the status bar, not the bigger peek with its
    // controls) shows for a few seconds when it's folded away behind a window or a full-screen app.
    // Meta+N again while it shows folds it away at once.
    // While shown this way it stays the status bar: it often comes up under a resting pointer, and
    // growing into the peek there would flicker as the pointer lands on and off its edge.
    property bool peekedByKeyboard: false
    function peekFromKeyboard() {
        if (open)
            return
        if (peekedByKeyboard) {
            peekTimer.stop()
            peekedByKeyboard = false
            return
        }
        revealForAMoment()
    }
    // The pointer at the top edge: shows it, never folds it away.
    function revealForAMoment() {
        if (open)
            return
        peekedByKeyboard = true
        peekTimer.restart()
    }
    // How long it shows (Settings → Behaviour → Show for a moment).
    property int peekMs: 4000
    Timer {
        id: peekTimer
        interval: island.peekMs
        // Stays while the pointer is on it.
        onTriggered: if (island.hovered || island.edgeHovered) restart(); else island.peekedByKeyboard = false
    }
    function toggleFromKeyboard() {
        // Open, but behind the app that went full screen since: bring it forward.
        if (open && coveredByFullScreen && !openedInFront) {
            openedInFront = true
            keyboardAway = false
            openedByKeyboard = true
            return
        }
        if (open) {
            open = false
            return
        }
        openedByKeyboard = true
        open = true
    }
    onOpenChanged: {
        if (open)
            peekedByKeyboard = false
        if (!open) {
            panelDrawn = false
            panelClip.frames = 0
            openedByDrag = false
            openedByKeyboard = false
            openedByClick = false
        }
        keyboardAway = false
        openedInFront = open && coveredByFullScreen
        if (open) {
            openedAt = Date.now()
            startTab = firstTab()
            alert = null
            menuOpen = false
        } else {
            requestedTab = ""
            if (flyer.visible)
                landCover()
        }
    }
    Timer {
        id: alertTimer
        // A notification stays while the pointer is on it.
        onTriggered: island.hovered && island.alert && island.alert.kind === "notification" ? restart() : island.alert = null
    }

    property var micApps: []
    property var cameraApps: []
    // File URLs dropped on the island, held until dragged out or removed.
    property var shelf: []
    onShelfChanged: openedByDrag = false
    property var links: []
    property var colors: []
    signal colorPickRequested()
    signal copyRequested(string text)
    property string requestedTab: ""
    // What the panel opens on otherwise: Home, or the first tab there is. Settled when it opens, so
    // moving tabs around doesn't switch it.
    property string startTab: "home"
    function firstTab() {
        const shown = L.shownTabs(tabOrder, hiddenTabs, history !== null && history.settings.save)
        return shown.includes("home") ? "home" : shown[0]
    }
    function addToShelf(urls) {
        shelf = shelf.concat(urls.filter(u => !shelf.includes(u)))
        requestedTab = "shelf"
        open = true
        if (panelLoader.item)
            panelLoader.item.tab = "shelf"
    }
    // With the battery ring showing, the mic dot sits inside it instead of taking its own space.
    readonly property bool micInRing: micApps.length > 0 && batteryRing.visible
    readonly property bool showIndicators: (micApps.length > 0 && !micInRing) || cameraApps.length > 0 || shelf.length > 0
    readonly property real indicatorWidth: showIndicators ? indicators.implicitWidth + 10 : 0
    readonly property bool cyclePaused: swipePause.running
    property int wheelAccum: 0
    property bool swipeUsed: false
    readonly property string mode: L.islandState(activities.length > 0, hovered && !foldsAway && !peekedByKeyboard, open, alert !== null, menuOpen, tourActive)
    readonly property bool playing: player !== null && player.playbackStatus === L.Status.Playing

    // The open panel's, on every tab; only rearranging Home takes some more, for its bar.
    readonly property int openHeight: 420
    readonly property var sizes: ({
        idle: { w: (idleMode !== "glances" ? idleWidth
                    : glance.kind === "event" ? Math.max(idleWidth, glance.link ? 290 : 230)
                    : glance.kind === "todo" ? Math.max(idleWidth, 250)
                    : glance.kind === "deviceLow" ? Math.max(idleWidth, 230)
                    : glance.kind === "clock" && glance.showBattery && glance.showTime && glance.showWeather ? Math.max(idleWidth, 200) + (glance.updates > 0 ? 44 : 0)
                    : glance.kind === "clock" && glance.updates > 0 ? idleWidth + 44
                    : idleWidth) + indicatorWidth + historyChipWidth, h: barHeight, r: cornerRadius },
        compact: { w: compactPillWidth + indicatorWidth, h: barHeight, r: cornerRadius },
        // Music is wider for its previous / play-pause / next buttons.
        peek: activity === "jobs" ? { w: 360, h: 22 + jobRows * 42, r: 20 } : { w: activity === "music" ? 390 : 330, h: 60, r: 20 },
        // 14 + 18: panelLoader's top and bottom margins.
        tour: { w: 420, h: 116, r: 26 },
        menu: { w: 290, h: 16 + menuRows.length * 36, r: 22 },
        open: { w: 860, h: panelLoader.item && panelLoader.item.fitHeight > 0 ? panelLoader.item.fitHeight + 14 + 18 : openHeight, r: 30 }
    })
    // Behind a full-screen app the pill folds into a sliver at the top edge; an alert grows out of it.
    property bool coveredByFullScreen: false
    property real sliverWidth: 120
    // A window under the island's spot, or auto hide: it folds away like a dock.
    property bool coveredByWindow: false
    // Something keeps the island folded away unless it's shown for a moment. Hovering then never grows
    // it into the peek: the pointer is often still on it as it folds, and for the whole fold it would
    // show the peek's bigger cover and buttons, a flash.
    readonly property bool foldsAway: coveredByFullScreen || hiddenByUser || coveredByWindow
    readonly property bool tucked: foldsAway && !peekedByKeyboard && !open && (mode === "idle" || mode === "compact" || mode === "peek")
    // Folded away from a window (not a full-screen app, whose top edge stays its own): a thin strip
    // at the screen's top edge brings the pill back when the pointer reaches it, like a dock.
    readonly property bool edgeReveal: coveredByWindow && !coveredByFullScreen && (mode === "idle" || mode === "compact" || mode === "peek")
    // The pointer is on that strip (set by the window, which owns it).
    property bool edgeHovered: false
    readonly property var size: mode === "alert" ? L.alertSize(alert.kind, barHeight, cornerRadius, alert)
                              : tucked ? { w: sliverWidth, h: 0, r: 6 }
                              : mode === "open" && !panelDrawn && closedSize ? closedSize
                              : sizes[mode]
    // What it opens from.
    property var closedSize: null
    onSizeChanged: if (mode !== "open") closedSize = size
    // In front of the full-screen app while it has something to show, until it has folded away.
    // A panel left open from before stays behind it.
    readonly property bool wantsFront: coveredByFullScreen && (open ? openedInFront : alert !== null || height > 0.5)
    property bool openedInFront: false
    onCoveredByFullScreenChanged: if (!coveredByFullScreen) openedInFront = false
    // Where the island sits in its parent; the window's input region must track position too, not just size.
    readonly property rect inputRect: Qt.rect(x, y, width, height)

    width: size.w
    height: size.h
    // Tucked behind a full-screen app the pill is a zero-height sliver; its contents mustn't spill out.
    // Coming back out of it too, until the pill is full height: unclipped, the cover and title
    // showed at full size, with no pill behind them, for the whole unfold.
    clip: tucked || (foldsAway && !open && height < size.h - 0.5)

    // Folding away uses no spring, so it never dips below the top edge. A pill growing or
    // shrinking for a lyric line settles quietly instead.
    // Whether it's folding is read from where each animation is heading, not from `tucked`: closing
    // the panel straight into the fold changes the size before `tucked` reaches these bindings, and
    // the spring then took the height below zero, a flash.
    // Back to the pill there's no spring either: from the panel's size it went far past, to a pill too
    // small for its own content.
    readonly property bool atRest: size.h <= barHeight
    Behavior on width {
        id: widthMotion
        NumberAnimation {
            readonly property bool fold: widthMotion.targetValue === island.sliverWidth
            duration: island.showsLyricLine ? 240 : (fold ? 260 : 350)
            easing.type: fold && !island.showsLyricLine ? Easing.InCubic : island.showsLyricLine || island.atRest ? Easing.OutCubic : Easing.OutBack
            easing.overshoot: 1.2
        }
    }
    Behavior on height {
        id: heightMotion
        NumberAnimation {
            readonly property bool fold: heightMotion.targetValue === 0
            duration: fold ? 260 : 350
            easing.type: fold ? Easing.InCubic : island.atRest ? Easing.OutCubic : Easing.OutBack
            easing.overshoot: 1.2
        }
    }

    // The position timer only runs while playing, so fetch once on open.
    onModeChanged: {
        if ((mode === "open" || mode === "peek") && player && player.updatePosition)
            player.updatePosition()
        // Whether the cover was on the pill just before the panel opened, for its flight in.
        if (mode !== "open" && mode !== "alert")
            musicWasShown = musicShown
    }

    function step(dir) {
        if (activities.length > 1)
            current = ((current + dir) % activities.length + activities.length) % activities.length
    }

    HoverHandler { id: hover }

    // Keeps the clock and "in N min" current; cheap enough not to align to the minute.
    Timer {
        interval: 15000
        repeat: true
        running: island.mode === "idle" && island.idleMode === "glances"
        onTriggered: island.refreshGlance()
    }
    Connections {
        target: island.calendar && island.calendar.changed ? island.calendar : null
        ignoreUnknownSignals: true
        function onChanged() { island.refreshGlance() }
    }

    Timer {
        interval: island.cycleInterval
        repeat: true
        running: island.activities.length > 1 && island.mode === "compact" && !island.cyclePaused
        onTriggered: island.step(1)
    }

    // A swipe holds the chosen activity on screen for a while before cycling resumes.
    Timer {
        id: swipePause
        interval: island.swipeHold
    }

    // A swipe ends once wheel events stop for a moment; until then it can step only once.
    Timer {
        id: swipeEnd
        interval: 250
        onTriggered: {
            island.swipeUsed = false
            island.wheelAccum = 0
        }
    }

    Timer {
        interval: 300
        running: island.openOnHover && island.hovered && !island.open && !island.menuOpen && island.mode !== "tour"
        onTriggered: island.open = true
    }

    // The menu closes once the pointer has left it for a moment.
    Timer {
        interval: 500
        running: island.menuOpen && !island.hovered
        onTriggered: island.menuOpen = false
    }

    Timer {
        interval: 1000
        repeat: true
        // The music peek has a seek bar too.
        running: (island.mode === "open" || island.musicShown && island.mode === "peek") && island.playing
        onTriggered: island.player.updatePosition()
    }

    // Notch: flush with the screen top, with small curves into the panel. Pill: four rounded corners.
    // Switching shrinks the curves away first, then rounds the top corners.
    Shape {
        id: notch
        objectName: "islandShape"
        // 0 is notch, 1 is pill.
        property real p: island.pill ? 1 : 0
        Behavior on p { NumberAnimation { duration: 450; easing.type: Easing.InOutCubic } }
        property real notchR: island.size.r
        property real pillR: Math.min(island.size.h / 2, Math.max(island.size.r, island.barHeight / 2))
        Behavior on notchR { NumberAnimation { duration: 350 } }
        Behavior on pillR { NumberAnimation { duration: 350 } }
        readonly property real r: notchR + (pillR - notchR) * p
        readonly property real ear: island.earSize * Math.max(0, 1 - 2 * p)
        readonly property real topR: r * Math.max(0, 2 * p - 1)
        // Only one of the two is ever non-zero, so one arc serves both.
        readonly property real corner: ear + topR
        readonly property int turn: topR > 0 ? PathArc.Clockwise : PathArc.Counterclockwise
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            objectName: "islandFill"
            fillColor: Qt.rgba(island.palette.window.r, island.palette.window.g, island.palette.window.b, island.fillOpacity)
            // A thin edge in the cover's colour while the music turn shows; a faint one in the light theme.
            readonly property bool tintEdge: island.coverTinted && island.musicShown
            strokeWidth: tintEdge || island.lightLook ? 1 : -1
            strokeColor: tintEdge ? Qt.rgba(island.coverTint.r, island.coverTint.g, island.coverTint.b, 0.55) : Qt.rgba(0, 0, 0, 0.14)
            startX: notch.topR - notch.ear; startY: 0
            PathLine { x: island.width + notch.ear - notch.topR; y: 0 }
            PathArc { x: island.width; y: notch.corner; radiusX: notch.corner; radiusY: notch.corner; direction: notch.turn }
            PathLine { x: island.width; y: island.height - notch.r }
            PathArc { x: island.width - notch.r; y: island.height; radiusX: notch.r; radiusY: notch.r }
            PathLine { x: notch.r; y: island.height }
            PathArc { x: 0; y: island.height - notch.r; radiusX: notch.r; radiusY: notch.r }
            PathLine { x: 0; y: notch.corner }
            PathArc { x: notch.topR - notch.ear; y: 0; radiusX: notch.corner; radiusY: notch.corner; direction: notch.turn }
        }
    }

    readonly property bool musicShown: activity === "music" && player !== null && (mode === "compact" || mode === "peek")
    property real verticalAccum: 0
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        onPressed: island.pressedForTrace()
        onClicked: mouse => {
            if (island.mode === "tour")
                return
            if (mouse.button === Qt.RightButton) {
                if (!island.open) {
                    island.menuOpen = !island.menuOpen
                }
                return
            }
            if (island.mode === "menu") {
                island.menuOpen = false
                return
            }
            if (mouse.button === Qt.MiddleButton) {
                if (island.player && !island.open)
                    island.player.PlayPause()
                return
            }
            if (island.mode === "alert" && island.alert.kind === "notification") {
                // The app's own default action opens the right chat or page; otherwise just the app.
                if (island.alert.hasDefault && island.alert.serverId > 0)
                    island.notificationAction(island.alert.serverId, "default", island.alert.desktopEntry || "", island.alert.origin || "")
                else
                    island.notificationClicked(island.alert.desktopEntry || "", island.alert.origin || "")
                island.alert = null
                return
            }
            if (island.mode === "alert" && (island.alert.kind === "event" || island.alert.kind === "quake") && island.alert.link) {
                island.linkRequested(island.alert.link)
                island.alert = null
                return
            }
            if (island.mode === "alert" && island.alert.kind === "disk") {
                island.diskUsageRequested()
                island.alert = null
                return
            }
            if (island.mode === "alert" && island.alert.kind === "job") {
                if (island.alert.ok && island.alert.folder)
                    island.linkRequested(island.alert.folder)
                island.alert = null
                return
            }
            island.openedByClick = true
            island.open = true
        }
        onWheel: wheel => {
            if (island.open) {
                wheel.accepted = false
                return
            }
            // Up and down: volume, or minutes on the timer's turn. Sideways: switch turns.
            if (Math.abs(wheel.angleDelta.y) > Math.abs(wheel.angleDelta.x)) {
                const v = L.wheelSteps(island.verticalAccum, L.scrollAmount(wheel.angleDelta.y, wheel.inverted))
                island.verticalAccum = v.accum
                if (v.steps === 0)
                    return
                if (island.activity === "timer" && island.timerActive && (island.mode === "compact" || island.mode === "peek")) {
                    const t = island.timer
                    const add = L.timerStepMinutes(t.paused ? t.pausedRemainingMs : t.remainingMs, v.steps)
                    if (add !== 0)
                        t.addMinutes(add)
                } else {
                    island.volumeStep(v.steps)
                }
                return
            }
            swipeEnd.restart()
            if (island.swipeUsed)
                return
            const r = L.wheelSteps(island.wheelAccum, -wheel.angleDelta.x)
            island.wheelAccum = r.accum
            if (r.steps !== 0) {
                island.swipeUsed = true
                island.step(r.steps > 0 ? 1 : -1)
                swipePause.restart()
            }
        }
    }

    Slide {
        shown: island.mode === "idle" && island.idleMode !== "nothing"

        Row {
            objectName: "glanceRow"
            visible: island.idleMode === "glances" && island.glance.kind !== "none"
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: -(island.indicatorWidth + island.historyChipWidth) / 2 - (batteryRing.visible ? 10 : 0)
            spacing: 7
            readonly property string kind: island.glance.kind
            readonly property color tint: kind === "event" ? palette.accent : kind === "batteryLow" || kind === "deviceLow" ? "#ff6b6b" : palette.windowText

            // The next task: tick the circle to mark it done.
            Rectangle {
                objectName: "glanceTodoCheck"
                visible: parent.kind === "todo"
                anchors.verticalCenter: parent.verticalCenter
                width: 14
                height: 14
                radius: 7
                color: todoCheckArea.containsMouse ? palette.accent : "transparent"
                border.color: palette.accent
                border.width: 1.5
                Text {
                    anchors.centerIn: parent
                    visible: todoCheckArea.containsMouse
                    text: "✓"
                    color: "#ffffff"
                    font.pixelSize: 9
                }
                MouseArea {
                    id: todoCheckArea
                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: island.todoDone(island.glance.id)
                }
            }
            Kirigami.Icon {
                visible: parent.kind !== "clock" && parent.kind !== "todo"
                anchors.verticalCenter: parent.verticalCenter
                width: 14
                height: 14
                source: parent.kind === "event" ? "view-calendar"
                      : parent.kind === "deviceLow" ? island.glance.icon
                      : "battery-010"
                color: parent.tint
                isMask: true
            }
            Text {
                objectName: "glanceTitle"
                visible: parent.kind !== "clock"
                width: Math.min(implicitWidth, island.width - 110 - island.historyChipWidth)
                anchors.verticalCenter: parent.verticalCenter
                text: island.glance.title || ""
                color: parent.kind === "batteryLow" || parent.kind === "deviceLow" ? "#ff8a8a" : palette.windowText
                font.pixelSize: 12
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
                elide: Text.ElideRight
            }
            Text {
                objectName: "glanceDetail"
                visible: parent.kind !== "clock"
                anchors.verticalCenter: parent.verticalCenter
                text: island.glance.detail || ""
                color: palette.placeholderText
                font.pixelSize: 12
            }

            Rectangle {
                objectName: "glanceJoin"
                visible: parent.kind === "event" && !!island.glance.link && island.glances.meetings !== false
                anchors.verticalCenter: parent.verticalCenter
                width: joinText.implicitWidth + 20
                height: 20
                radius: 10
                color: joinArea.containsMouse ? Qt.lighter(palette.accent, 1.15) : palette.accent
                Text {
                    id: joinText
                    anchors.centerIn: parent
                    text: "Join"
                    color: "#ffffff"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
                MouseArea {
                    id: joinArea
                    anchors.fill: parent
                    anchors.margins: -4
                    hoverEnabled: true
                    onClicked: island.linkRequested(island.glance.link)
                }
            }

            Text {
                objectName: "glanceTime"
                visible: parent.kind === "clock" && island.glance.showTime
                anchors.verticalCenter: parent.verticalCenter
                text: island.glance.time || ""
                color: palette.windowText
                font.pixelSize: 12
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
            Rectangle {
                visible: parent.kind === "clock" && island.glance.showTime && island.glance.showWeather
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: 12
                color: palette.dark
            }
            Kirigami.Icon {
                visible: parent.kind === "clock" && island.glance.showWeather
                anchors.verticalCenter: parent.verticalCenter
                width: 14
                height: 14
                source: W.describe(island.weather ? island.weather.code : -1).icon
                color: palette.windowText
                isMask: true
            }
            Text {
                objectName: "glanceWeather"
                visible: parent.kind === "clock" && island.glance.showWeather
                anchors.verticalCenter: parent.verticalCenter
                text: island.weather ? island.weather.temperature + "°" : ""
                color: palette.windowText
                font.pixelSize: 12
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
            Rectangle {
                visible: parent.kind === "clock" && island.glance.updates > 0 && (island.glance.showTime || island.glance.showWeather)
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: 12
                color: palette.dark
            }
            Kirigami.Icon {
                visible: parent.kind === "clock" && island.glance.updates > 0
                anchors.verticalCenter: parent.verticalCenter
                width: 14
                height: 14
                source: "update-none"
                fallback: "view-refresh"
                color: palette.windowText
                isMask: true
            }
            Item {
                visible: parent.kind === "clock" && island.glance.updates > 0
                anchors.verticalCenter: parent.verticalCenter
                width: updatesCount.implicitWidth
                height: updatesCount.implicitHeight
                Text {
                    id: updatesCount
                    objectName: "glanceUpdates"
                    text: island.glance.updates || ""
                    color: palette.windowText
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
                // Opens the list of updates; covers the icon before the count too.
                MouseArea {
                    objectName: "glanceUpdatesArea"
                    anchors.fill: parent
                    anchors.margins: -8
                    anchors.leftMargin: -26
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        island.requestedTab = "updates"
                        island.open = true
                    }
                }
            }
        }

        // Battery level as a ring at the right end; green while plugged in.
        Shape {
            id: batteryRing
            objectName: "batteryRing"
            visible: island.idleMode === "glances" && island.glance.kind === "clock" && !!island.glance.showBattery
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            anchors.rightMargin: 12 + island.indicatorWidth
            width: 14
            height: 14
            preferredRendererType: Shape.CurveRenderer
            readonly property string tip: L.batteryTooltip(island.battery, island.batteryState, island.batteryMinutes)
                + (island.micInRing ? "\n" + L.privacyText(island.micApps, []) : "")
            // Point at the ring for the battery's details.
            HoverHandler {
                id: batteryHover
                margin: 6
            }
            readonly property bool tipShown: batteryHover.hovered
            QQC.ToolTip.visible: tipShown
            QQC.ToolTip.text: tip
            QQC.ToolTip.delay: 300
            ShapePath {
                fillColor: "transparent"
                strokeColor: palette.dark
                strokeWidth: 2.2
                PathAngleArc { centerX: 7; centerY: 7; radiusX: 5.5; radiusY: 5.5; startAngle: 0; sweepAngle: 360 }
            }
            ShapePath {
                fillColor: "transparent"
                strokeColor: island.charging ? "#30d158" : palette.windowText
                strokeWidth: 2.2
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: 7; centerY: 7; radiusX: 5.5; radiusY: 5.5
                    startAngle: -90
                    sweepAngle: 360 * Math.max(0, Math.min(100, island.battery)) / 100
                    Behavior on sweepAngle { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
                }
            }
            // The mic dot, drawn by the ring itself so both share the exact centre.
            ShapePath {
                fillColor: island.micInRing ? "#ff9f0a" : "transparent"
                strokeColor: "transparent"
                PathAngleArc { centerX: 7; centerY: 7; radiusX: 2.6; radiusY: 2.6; startAngle: 0; sweepAngle: 360 }
            }
        }

        // Same shape as the jobs chip, in amber, so new notifications never read as a download or the battery.
        Rectangle {
            id: historyChip
            objectName: "historyChip"
            visible: island.showHistoryChip
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: batteryRing.visible ? batteryRing.left : parent.right
            anchors.rightMargin: batteryRing.visible ? 8 : 12 + island.indicatorWidth
            width: historyRow.implicitWidth + 12
            height: 18
            radius: 9
            color: historyArea.containsMouse ? "#4a3815" : "#33270f"
            // Opens the Notifications tab.
            MouseArea {
                id: historyArea
                objectName: "historyChipArea"
                anchors.fill: parent
                anchors.margins: -5
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    island.requestedTab = "notifications"
                    island.open = true
                }
            }
            Row {
                id: historyRow
                anchors.centerIn: parent
                spacing: 4
                Kirigami.Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 11
                    height: 11
                    source: "notifications"
                    color: "#ffb340"
                    isMask: true
                }
                Text {
                    objectName: "historyChipText"
                    anchors.verticalCenter: parent.verticalCenter
                    text: island.newNotifications
                    color: "#ffb340"
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
            }
        }

        IdleArt {
            objectName: "idleArt"
            visible: island.idleMode === "animation" && island.idleAnimation.startsWith("builtin:")
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            name: visible ? island.idleAnimation.slice(8) : ""
            playing: visible && !island.userIdle && (!island.animateOnHoverOnly || island.hovered)
        }

        AnimatedImage {
            objectName: "idleAnimation"
            visible: island.idleMode === "animation" && !island.idleAnimation.startsWith("builtin:")
            anchors.centerIn: parent
            width: island.width - 24
            height: island.height - 8
            fillMode: Image.PreserveAspectFit
            source: visible ? island.idleAnimation : ""
            // Playing all day keeps the GPU awake, so by default it only plays under the pointer.
            playing: visible && !island.userIdle && (!island.animateOnHoverOnly || island.hovered)
            asynchronous: true
        }
    }

    readonly property bool showMusic: activity === "music" && (mode === "compact" || mode === "peek")
    readonly property bool showTimer: activity === "timer" && (mode === "compact" || mode === "peek")
    readonly property bool showJobs: activity === "jobs" && (mode === "compact" || mode === "peek")
    readonly property color jobInk: Qt.lighter(palette.accent, 1.45)
    readonly property color jobTile: Qt.rgba(palette.accent.r, palette.accent.g, palette.accent.b, 0.22)
    // Pomodoro phases colour the countdown: tomato while focusing, green on a break.
    readonly property color timerTint: timer && timer.pomodoro ? (timer.phase === "work" ? "#ff6b5a" : "#30d158") : palette.brightText
    readonly property string timerText: timerActive ? L.countdownText(timer.paused ? timer.pausedRemainingMs : timer.remainingMs) : ""

    // Jobs never use a circle, so they can't be mistaken for the idle battery ring.
    component JobTile: Rectangle {
        width: 18
        height: 18
        radius: 6
        color: island.jobTile
        Kirigami.Icon {
            anchors.centerIn: parent
            width: 12
            height: 12
            source: "download-symbolic"
            color: island.jobInk
            isMask: true
        }
    }

    // Shown on the music and timer turns while jobs run.
    component JobChip: Rectangle {
        objectName: "jobChip"
        visible: island.jobs.count > 0 && island.mode === "compact"
        anchors.verticalCenter: parent.verticalCenter
        width: chipRow.implicitWidth + 12
        height: 18
        radius: 9
        color: island.jobTile
        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: 4
            Kirigami.Icon {
                anchors.verticalCenter: parent.verticalCenter
                width: 10
                height: 10
                source: "download-symbolic"
                color: island.jobInk
                isMask: true
            }
            Text {
                objectName: "jobChipText"
                anchors.verticalCenter: parent.verticalCenter
                text: (island.jobs.count > 1 ? island.jobs.count + " · " : "") + island.jobs.percent + "%"
                color: island.jobInk
                font.pixelSize: 11
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }
    }


    Slide {
        shown: island.showMusic

        CoverArt {
            id: art
            readonly property int side: island.mode === "peek" ? 34 : 18
            width: side
            height: side
            radius: Math.round(side * 0.36)
            x: island.mode === "peek" ? 12 : 8
            y: (island.height - side) / 2
            source: island.player ? island.artUrl : ""
            fallbackIcon: island.player ? island.player.iconName || island.player.desktopEntry || "" : ""
        }

        Bars {
            id: musicBars
            objectName: "bars"
            visible: island.mode === "compact"
            // Only while it shows: its loop would redraw the open panel at full speed.
            running: island.playing && island.mode === "compact" && !island.unseen
            level: island.audioLevel
            color: island.coverTinted ? island.coverTint : palette.brightText
            anchors.right: parent.right
            anchors.rightMargin: 10 + island.indicatorWidth
            anchors.verticalCenter: parent.verticalCenter
        }

        // The song title between the cover and the bars, or the lyric line being sung when there
        // is one. A line too long for the gap scrolls slowly right to left, pausing at the start
        // of each pass.
        Item {
            id: compactTitle
            objectName: "compactTitle"
            visible: island.mode === "compact"
            anchors.left: art.right
            anchors.leftMargin: 8
            anchors.right: musicBars.left
            anchors.rightMargin: 8
            anchors.verticalCenter: art.verticalCenter
            height: compactTitleText.implicitHeight
            clip: true

            readonly property bool lyric: island.showsLyricLine && island.pillLyric !== ""
            readonly property string title: lyric ? island.pillLyric : (island.player ? island.player.track || "" : "")
            readonly property int gap: 40
            // The room the words will have once the pill has settled: while it grows for a lyric
            // line this is already the end width, so a line that fits never starts scrolling.
            readonly property real room: lyric ? Math.max(0, island.compactPillWidth - 70) : width
            readonly property bool scrolls: compactTitleText.implicitWidth > room
            readonly property real distance: compactTitleText.implicitWidth + gap
            // 0 at the start of a pass; the marquee moves it left while a line scrolls.
            property real scrollX: 0
            onTitleChanged: {
                restartScroll()
                lineFade.restart()
            }
            onScrollsChanged: restartScroll()
            onVisibleChanged: restartScroll()

            function restartScroll() {
                marqueeScroll.stop()
                scrollX = 0
                if (scrolls && visible)
                    marqueeScroll.start()
            }

            Row {
                id: marquee
                // A lyric line sits in the middle of the gap between the cover and the bars.
                x: compactTitle.scrolls ? compactTitle.scrollX
                   : compactTitle.lyric ? (compactTitle.width - compactTitleText.implicitWidth) / 2
                   : 0
                spacing: compactTitle.gap
                Text {
                    id: compactTitleText
                    objectName: "compactTitleText"
                    text: compactTitle.title
                    color: palette.windowText
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
                // A second copy follows the first, so the loop has no jump.
                Text {
                    visible: compactTitle.scrolls
                    text: compactTitle.title
                    color: palette.windowText
                    font: compactTitleText.font
                }
            }

            // Each new lyric line comes in softly instead of snapping over the old one.
            NumberAnimation {
                id: lineFade
                target: marquee
                property: "opacity"
                from: 0
                to: 1
                duration: 180
                easing.type: Easing.OutQuad
            }

            SequentialAnimation {
                id: marqueeScroll
                loops: Animation.Infinite
                paused: running && island.unseen
                PauseAnimation { duration: 1500 }
                NumberAnimation {
                    target: compactTitle
                    property: "scrollX"
                    from: 0
                    to: -compactTitle.distance
                    // About 30 pixels a second, or 80 for a lyric line, which won't stay long.
                    duration: compactTitle.distance / (compactTitle.lyric ? 80 : 30) * 1000
                }
            }
        }

        Column {
            visible: island.mode === "peek"
            anchors.left: art.right
            anchors.leftMargin: 10
            anchors.right: peekPrevious.left
            anchors.rightMargin: 6
            anchors.verticalCenter: art.verticalCenter

            Text {
                objectName: "title"
                width: parent.width
                text: island.player ? island.player.track : ""
                color: palette.windowText
                font.pixelSize: 13
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            Text {
                objectName: "artist"
                width: parent.width
                text: island.player ? island.player.artist : ""
                color: palette.placeholderText
                font.pixelSize: 12
                elide: Text.ElideRight
            }
        }

        PeekSeekBar {
            island: island
            visible: island.mode === "peek" && island.player !== null && island.player.length > 0
            anchors.left: art.left
            anchors.right: peekNext.right
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 1
            height: 10
        }

        ControlButton {
            id: peekPrevious
            objectName: "peekPrevious"
            visible: island.mode === "peek"
            enabled: island.player !== null && island.player.canGoPrevious !== false
            opacity: enabled ? 1 : 0.4
            anchors.right: peekPlayPause.left
            anchors.verticalCenter: parent.verticalCenter
            iconName: "media-skip-backward"
            onClicked: island.player.Previous()
        }

        ControlButton {
            id: peekPlayPause
            objectName: "peekPlayPause"
            visible: island.mode === "peek"
            anchors.right: peekNext.left
            anchors.verticalCenter: parent.verticalCenter
            iconName: island.playing ? "media-playback-pause" : "media-playback-start"
            onClicked: island.player.PlayPause()
        }

        ControlButton {
            id: peekNext
            objectName: "peekNext"
            visible: island.mode === "peek"
            enabled: island.player !== null && island.player.canGoNext !== false
            opacity: enabled ? 1 : 0.4
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            iconName: "media-skip-forward"
            onClicked: island.player.Next()
        }

        JobChip {
            anchors.right: musicBars.left
            anchors.rightMargin: 8
        }
    }

    Slide {
        shown: island.showTimer

        Kirigami.Icon {
            id: timerIcon
            readonly property int side: island.mode === "peek" ? 24 : 16
            x: island.mode === "peek" ? 16 : 10
            anchors.verticalCenter: parent.verticalCenter
            width: side
            height: side
            source: "chronometer"
            color: island.timer && island.timer.pomodoro ? island.timerTint : palette.windowText
            isMask: true
        }

        Text {
            id: timerCountdown
            objectName: "timerText"
            visible: island.mode === "compact"
            anchors.right: parent.right
            anchors.rightMargin: 12 + island.indicatorWidth
            anchors.verticalCenter: parent.verticalCenter
            text: island.timerText
            color: island.timerTint
            font.pixelSize: 13
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }

        Column {
            visible: island.mode === "peek"
            anchors.left: timerIcon.right
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            Text {
                text: island.timerActive && island.timer.paused ? "Timer paused" : "Timer"
                color: palette.placeholderText
                font.pixelSize: 12
            }
            Text {
                objectName: "peekTimerText"
                text: island.timerText
                color: island.timer && island.timer.pomodoro ? island.timerTint : palette.windowText
                font.pixelSize: 15
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }

        ControlButton {
            objectName: "peekTimerToggle"
            visible: island.mode === "peek"
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            iconName: island.timerActive && island.timer.running ? "media-playback-pause" : "media-playback-start"
            onClicked: island.timer.running ? island.timer.pause() : island.timer.resume()
        }

        JobChip {
            anchors.right: timerCountdown.left
            anchors.rightMargin: 8
        }
    }

    Slide {
        shown: island.showJobs

        JobTile {
            id: jobsTile
            visible: island.mode === "compact"
            x: 8
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            objectName: "jobsTitle"
            visible: island.mode === "compact"
            anchors.left: jobsTile.right
            anchors.leftMargin: 8
            anchors.right: jobsPercent.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: island.jobs.count === 1 ? L.jobName(island.jobs.shown[0]) : island.jobs.count + " jobs"
            color: palette.windowText
            font.pixelSize: 12
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Text {
            id: jobsPercent
            objectName: "jobsPercent"
            visible: island.mode === "compact"
            anchors.right: parent.right
            anchors.rightMargin: 12 + island.indicatorWidth
            anchors.verticalCenter: parent.verticalCenter
            text: island.jobs.percent + "%"
            color: palette.placeholderText
            font.pixelSize: 12
            font.features: { "tnum": 1 }
        }
        // Combined progress along the bottom edge.
        Rectangle {
            visible: island.mode === "compact"
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.bottomMargin: 1
            height: 2
            radius: 1
            color: palette.button
            Rectangle {
                objectName: "jobsLine"
                width: parent.width * island.jobs.percent / 100
                height: parent.height
                radius: 1
                color: palette.accent
                Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
            }
        }

        Column {
            objectName: "jobsList"
            visible: island.mode === "peek"
            anchors.fill: parent
            anchors.topMargin: 12
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            Repeater {
                model: island.mode === "peek" ? island.jobs.shown.slice(0, island.jobs.count > 4 ? 3 : 4) : []
                delegate: Item {
                    id: row
                    required property var modelData
                    width: parent.width
                    height: 42
                    JobTile { id: rowTile; y: 2 }
                    Column {
                        anchors.left: rowTile.right
                        anchors.leftMargin: 10
                        anchors.right: rowPercent.left
                        anchors.rightMargin: 10
                        spacing: 3
                        Text {
                            width: parent.width
                            text: L.jobName(row.modelData)
                            color: palette.windowText
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Text {
                            readonly property string timeLeft: L.jobTimeLeft(row.modelData)
                            width: parent.width
                            text: island.jobs.count === 1 && row.modelData.totalBytes > 0
                                  ? L.formatSize(row.modelData.processedBytes || 0) + " of " + L.formatSize(row.modelData.totalBytes)
                                    + (row.modelData.speed > 0 ? " · " + L.formatSize(row.modelData.speed) + "/s" : "") + (timeLeft ? " · " + timeLeft + " left" : "")
                                  : L.jobVerb(row.modelData) + (timeLeft ? " · " + timeLeft + " left" : "")
                            color: palette.placeholderText
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                        Rectangle {
                            width: parent.width
                            height: 3
                            radius: 1.5
                            color: palette.button
                            Rectangle {
                                width: parent.width * (row.modelData.percent || 0) / 100
                                height: parent.height
                                radius: 1.5
                                color: palette.accent
                            }
                        }
                    }
                    Text {
                        id: rowPercent
                        anchors.right: parent.right
                        y: 4
                        text: (row.modelData.percent || 0) + "%"
                        color: palette.placeholderText
                        font.pixelSize: 12
                        font.features: { "tnum": 1 }
                    }
                }
            }
            Text {
                objectName: "jobsMore"
                visible: island.jobs.count > 4
                height: 30
                verticalAlignment: Text.AlignVCenter
                leftPadding: 28
                text: "+" + (island.jobs.count - 3) + " more"
                color: palette.placeholderText
                font.pixelSize: 12
            }
        }
    }

    Row {
        objectName: "dots"
        visible: island.activities.length > 1 && island.mode === "compact"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 3
        spacing: 4
        Repeater {
            model: island.activities.length
            delegate: Rectangle {
                id: dot
                required property int index
                width: 4
                height: 4
                radius: 2
                color: dot.index === island.current % island.activities.length ? palette.windowText : palette.mid
            }
        }
    }

    TourCard { island: island }


    PillMenu { island: island }

    AlertView {
        alert: island.alert
        shown: island.mode === "alert"
        onButtonClicked: key => {
            if (island.alert && island.alert.serverId > 0)
                island.notificationAction(island.alert.serverId, key, island.alert.desktopEntry || "", island.alert.origin || "")
            island.alert = null
        }
    }

    // Mic and camera dots, plus the shelf count; they sit at the right end of the closed pill.
    Row {
        id: indicators
        objectName: "indicators"
        visible: island.showIndicators && (island.mode === "idle" || island.mode === "compact")
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
        HoverHandler { id: indicatorHover }
        QQC.ToolTip.visible: indicatorHover.hovered && L.privacyText(island.micApps, island.cameraApps) !== ""
        QQC.ToolTip.text: L.privacyText(island.micApps, island.cameraApps)
        QQC.ToolTip.delay: 300

        Row {
            visible: island.shelf.length > 0
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Kirigami.Icon {
                anchors.verticalCenter: parent.verticalCenter
                width: 12
                height: 12
                source: "folder-download-symbolic"
                color: palette.placeholderText
                isMask: true
            }
            Text {
                objectName: "shelfCount"
                anchors.verticalCenter: parent.verticalCenter
                text: island.shelf.length
                color: palette.placeholderText
                font.pixelSize: 11
                font.features: { "tnum": 1 }
            }
        }
        Rectangle {
            objectName: "micDot"
            visible: island.micApps.length > 0 && !island.micInRing
            anchors.verticalCenter: parent.verticalCenter
            width: 7
            height: 7
            radius: 3.5
            color: "#ff9f0a"
        }
        Rectangle {
            objectName: "cameraDot"
            visible: island.cameraApps.length > 0
            anchors.verticalCenter: parent.verticalCenter
            width: 7
            height: 7
            radius: 3.5
            color: "#30d158"
        }
    }

    DropArea {
        id: islandDrop
        anchors.fill: parent
        onEntered: drag => drag.accepted = drag.hasUrls
        onDropped: drop => island.addToShelf(drop.urls.map(u => String(u)))
    }

    // Opening from the music turn: the pill's cover flies to its place in the panel while the
    // island grows.
    property bool animateOpen: true
    CoverFlyer {
        id: flyer
        island: island
    }
    function landCover() { flyer.land() }
    property bool musicWasShown: false
    onMusicShownChanged: if (musicShown) musicWasShown = true
    function flyCoverIn() {
        if (!animateOpen || !musicWasShown || !panelLoader.item || !island.parent)
            return
        const target = panelLoader.item.coverTarget()
        if (target)
            flyer.fly(art, target, panelLoader.item)
    }

    readonly property int panelSide: 18
    readonly property int panelTop: 14
    readonly property int panelBottom: 18
    // The panel is built and has been drawn once, unseen. Only then does the island grow: started
    // before, its animation spent its first part waiting for that and jumped to half its size.
    property bool panelDrawn: false
    onPanelDrawnChanged: if (panelDrawn) flyer.go()
    Connections {
        target: island.Window.window
        enabled: island.open && !island.panelDrawn && panelLoader.item !== null
        // Not right after that first frame, which takes long: its time would count as the animation's.
        function onFrameSwapped() {
            if (++panelClip.frames < 2)
                island.Window.window.update()
            else
                island.panelDrawn = true
        }
    }
    // For a window that isn't drawn at all.
    Timer {
        interval: 150
        running: island.open && !island.panelDrawn && panelLoader.item !== null
        onTriggered: island.panelDrawn = true
    }
    // Clipped while the island grows: what isn't uncovered yet would lie bare on the windows below.
    Item {
        id: panelClip
        objectName: "panelClip"
        property int frames: 0
        anchors.fill: parent
        clip: !island.panelDrawn || island.width < island.size.w - 0.5 || island.height < island.size.h - 0.5
        // Not 0, or it wouldn't be drawn.
        opacity: island.panelDrawn ? 1 : 0.004
        Behavior on opacity {
            NumberAnimation { duration: 160 }
        }

        Loader {
            id: panelLoader
            active: island.open
            onLoaded: {
                // The keys (← →, Tab, 1-9, Esc) go to the panel: left alone, focus stayed on the island itself.
                item.forceActiveFocus()
                island.panelReady()
                island.flyCoverIn()
            }
            focus: true
            // Its open size from the start, in its place on screen: the island uncovers it as it grows.
            // Laid out again for every size on the way, the cards moved over each other.
            x: (parent.width - width) / 2
            y: island.panelTop
            width: island.sizes.open.w - 2 * island.panelSide
            height: island.sizes.open.h - island.panelTop - island.panelBottom
            sourceComponent: HomePanel {
                tab: island.requestedTab || island.startTab
                fullWidth: island.sizes.open.w - island.panelSide - island.panelSide
                fullHeight: island.openHeight - island.panelTop - island.panelBottom
                edgeSide: island.panelSide
                edgeBottom: island.panelBottom
                edgeRadius: notch.r
                songClock: island.songClock
                onCloseRequested: island.open = false
                onPinRequested: island.pinPicked(!island.pinned)
                showJoin: island.glances.meetings !== false
                onLinkRequested: url => {
                    island.open = false
                    island.linkRequested(url)
                }
                shelf: island.shelf
                onShelfChanged: island.shelf = shelf
                links: island.links
                colors: island.colors
                onColorPickRequested: {
                    island.open = false
                    island.colorPickRequested()
                }
                onCopyRequested: text => island.copyRequested(text)
                clipboard: island.clipboard
                notes: island.notes
                todos: island.todos
                updatePackages: island.updatePackages
                devices: island.devices
                mainDevice: island.mainDevice
                receiverBlocked: island.receiverBlocked
                onMainDevicePicked: id => island.mainDevicePicked(id)
                onDeviceSettingPicked: (id, key, value) => island.deviceSettingPicked(id, key, value)
                onUpgradeRequested: {
                    island.open = false
                    island.upgradeRequested()
                }
                lyrics: island.lyrics
                showLyrics: island.musicLyrics
                onLyricsPicked: on => island.musicLyricsPicked(on)
                holidays: island.holidays
                observances: island.observances
                history: island.history
                newNotifications: island.newNotifications
                onNotificationsLeft: island.notificationsLeft()
                onNotificationClicked: (entry, origin) => {
                    island.open = false
                    island.notificationClicked(entry, origin)
                }
                player: island.player
                playerChoices: island.playerChoices
                onPlayerPicked: p => island.playerPicked(p)
                artUrl: island.artUrl
                musicTint: island.coverTinted ? island.coverTint : palette.brightText
                accentTint: island.musicTint
                timer: island.timer
                weather: island.weather
                calendar: island.calendar
                now: island.now
                showQuickButtons: island.systemControls
                quickHidden: island.quickHidden
                tabOrder: island.tabOrder
                hiddenTabs: island.hiddenTabs
                buttonOrder: island.buttonOrder
                homeOrder: island.homeOrder
                onArranged: (what, order) => island.arranged(what, order)
                showTime: island.panelTime
                showDate: island.panelDate
                hour12: island.hour12
                sound: island.sound
                onSettingsRequested: {
                    island.open = false
                    island.settingsRequested()
                }
            }
        }
    }

    // The mouse's way to fold the panel back: a bar in the empty margin under its content, shown as
    // the pointer comes near the bottom edge.
    Item {
        id: foldHandle
        objectName: "foldHandle"
        readonly property bool near: hover.hovered && hover.point.position.y > island.height - 56
        readonly property bool shown: island.mode === "open" && (near || foldHover.hovered)
                                      && !(panelLoader.item && panelLoader.item.arranging)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: 260
        height: island.panelBottom
        enabled: shown
        visible: opacity > 0
        opacity: shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 150 } }
        Rectangle {
            objectName: "foldBar"
            anchors.centerIn: parent
            width: foldHover.hovered ? 96 : 56
            height: foldHover.hovered ? 5 : 4
            radius: height / 2
            color: island.palette.brightText
            opacity: foldHover.hovered ? 0.9 : 0.4
            Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 150 } }
        }
        HoverHandler {
            id: foldHover
            cursorShape: Qt.PointingHandCursor
        }
        MouseArea {
            anchors.fill: parent
            onClicked: island.open = false
        }
    }

    // Keeps the panel open while other windows are used: a small right-angled latch outside the panel's
    // bottom right corner, which comes up as the pointer nears it. A click snaps it into the space the
    // rounded corner leaves, so that the panel has a square corner for as long as it is pinned.
    readonly property rect latchRect: latch.ready ? Qt.rect(x + latch.x, y + latch.y, latch.width, latch.height) : Qt.rect(0, 0, 0, 0)
    Item {
        id: latch
        objectName: "pinButton"
        // There to be found by the pointer, from inside the panel or from outside.
        readonly property bool ready: island.mode === "open" && island.panelDrawn && !(panelLoader.item && panelLoader.item.arranging && !island.pinned)
        readonly property bool near: hover.hovered && Math.hypot(island.width - hover.point.position.x, island.height - hover.point.position.y) < 130
        readonly property bool shown: ready && (island.pinned || near || latchArea.containsMouse)
        readonly property bool locked: island.pinned
        // It has the shape of what the rounded corner leaves of a square one, less its thinnest ends.
        readonly property real r: notch.r
        readonly property real tip: 1.5
        readonly property real arm: r - Math.sqrt(2 * r * tip - tip * tip)
        // How far outside the panel it takes clicks.
        readonly property int reach: 10
        // How far it is out of its place in the corner. Locked, it is in it; pressed, it draws back first.
        property real gap: latchArea.pressed ? 8 : locked ? 0 : shown ? 5 : 8
        Behavior on gap {
            NumberAnimation {
                duration: latch.locked && !latchArea.pressed ? 260 : 140
                easing.type: latch.locked && !latchArea.pressed ? Easing.OutBack : Easing.OutCubic
                easing.overshoot: 2.5
            }
        }
        x: island.width - r
        y: island.height - r
        width: r + reach
        height: r + reach
        visible: ready
        Shape {
            objectName: "pinLatch"
            x: latch.gap
            y: latch.gap
            width: latch.r
            height: width
            preferredRendererType: Shape.CurveRenderer
            opacity: latch.shown ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 150 } }
            ShapePath {
                id: latchPath
                // Half the outline is outside the path: the edge itself stays inside the panel's bounds.
                readonly property real edge: latch.r - 0.5
                readonly property real start: latch.r - latch.arm
                // Solid, with a thin dark edge: any window or wallpaper may be behind it.
                fillColor: latch.locked ? island.palette.accent : latchArea.containsMouse ? "#ffffff" : "#b4b4b8"
                Behavior on fillColor { ColorAnimation { duration: 150 } }
                strokeColor: Qt.rgba(0, 0, 0, 0.35)
                strokeWidth: 1
                // Round the panel's corner, and back by the right angle.
                startX: latch.r - latch.tip; startY: latchPath.start
                PathArc { x: latchPath.start; y: latch.r - latch.tip; radiusX: latch.r; radiusY: latch.r }
                PathLine { x: latchPath.start; y: latchPath.edge }
                PathLine { x: latchPath.edge - 2; y: latchPath.edge }
                PathArc { x: latchPath.edge; y: latchPath.edge - 2; radiusX: 2; radiusY: 2; direction: PathArc.Counterclockwise }
                PathLine { x: latchPath.edge; y: latchPath.start }
                PathLine { x: latch.r - latch.tip; y: latchPath.start }
            }
        }
        MouseArea {
            id: latchArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            // Only outside the panel's rounded corner, and just inside its edge: the rest is the tab's.
            containmentMask: QtObject {
                function contains(p: point): bool {
                    if (p.x < 0 || p.y < 0 || p.x > latch.width || p.y > latch.height)
                        return false
                    return Math.hypot(Math.max(0, p.x), Math.max(0, p.y)) > latch.r - 3
                }
            }
            onClicked: island.pinPicked(!island.pinned)
        }
        QQC.ToolTip.visible: latchArea.containsMouse && !latchArea.pressed
        QQC.ToolTip.text: "Keep open while using other windows (P)"
        QQC.ToolTip.delay: 500
    }
}
