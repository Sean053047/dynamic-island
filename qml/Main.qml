import QtQuick
import QtQml.Models
import org.kde.kirigami as Kirigami
import Island
import "logic.js" as L

// Everything there is one of: where the music, batteries, notifications and the rest come from. The
// island itself is a window on each screen it shows on (windows, below).
Item {
    id: root

    // `dynamic-island --trace` logs how long opening the panel takes, step by step.
    readonly property bool trace: Qt.application.arguments.indexOf("--trace") >= 0
    property real traceStart: 0
    function traceStep(what) {
        if (!trace)
            return
        if (what === "click")
            traceStart = Date.now()
        console.log("trace", new Date().toISOString().slice(11, 23), "+" + (traceStart ? Date.now() - traceStart : 0) + " ms", what)
    }

    // The screens to show on, by name: the primary one, or all of them.
    readonly property var screenNames: Array.from(Qt.application.screens).map(s => s.name).filter(n => n !== "")
    // KWin says which one is primary a moment after the start; without an answer it's the first.
    property bool waited: false
    Timer {
        interval: 1500
        running: true
        onTriggered: root.waited = true
    }
    readonly property var wantedScreens: L.islandScreens(prefs.behaviour.allScreens, screenNames, fullScreen.primary, waited)
    onWantedScreensChanged: syncScreens()
    // Only what changed: a second screen coming or going leaves the island on the first alone.
    ListModel { id: screenModel }
    function syncScreens() {
        for (let i = screenModel.count - 1; i >= 0; --i)
            if (!wantedScreens.includes(screenModel.get(i).name))
                screenModel.remove(i)
        for (const n of wantedScreens) {
            let there = false
            for (let i = 0; i < screenModel.count; ++i)
                there = there || screenModel.get(i).name === n
            if (!there)
                screenModel.append({ name: n })
        }
    }
    property var windows: []
    readonly property var islands: windows.map(w => w.island)
    function listWindows() {
        const all = []
        for (let i = 0; i < windowMaker.count; ++i)
            if (windowMaker.objectAt(i))
                all.push(windowMaker.objectAt(i))
        windows = all
    }
    // The screen in use: where a window was used last, or a panel opened since.
    property string focusScreen: ""
    // The one the shortcuts open: on that screen, else the first.
    function islandInUse() {
        const w = windows.find(w => w.name === focusScreen) || windows[0]
        return w ? w.island : null
    }
    // Nowhere to show an alert: every pill is an open panel.
    readonly property bool busy: islands.every(i => i.open)
    readonly property bool anyFullScreen: windows.some(w => w.fullScreenHere)
    // Kept here, so every screen has the same.
    property bool hiddenByUser: false
    property var shelf: []
    function closePanels(except) {
        for (const i of islands)
            if (i !== except)
                i.open = false
    }

    // One of L.VISIBILITY.
    readonly property string visibilityMode: L.visibility(prefs.behaviour.visibility, prefs.behaviour.dodgeWindows)
    Prefs {
        id: prefs
        location: "file://" + AppConfig.path
    }

    BlurSettings { id: blurSettings }

    // Made when it's opened and gone once closed: it holds over 20 MB, and as much graphics memory.
    property var settingsWindow: null
    property int settingsPage: 0
    Connections {
        target: root.settingsWindow
        function onVisibleChanged() { if (!root.settingsWindow.visible) dropSettings.restart() }
    }
    Timer {
        id: dropSettings
        interval: 300
        onTriggered: {
            if (!root.settingsWindow || root.settingsWindow.visible)
                return
            root.settingsPage = root.settingsWindow.page
            root.settingsWindow.destroy()
            root.settingsWindow = null
            releaseMemory.restart()
        }
    }
    // What the panel and Settings leave behind, handed back once they've been closed for a while.
    Timer {
        id: releaseMemory
        interval: 10000
        onTriggered: if (!root.settingsWindow && !root.islands.some(i => i.open)) Memory.release(root.windows)
    }
    Component {
        id: settingsComponent
        SettingsWindow {
            calendar: calendarSource
            placeCountry: root.placeCountry
            appConfig: AppConfig
            blur: blurSettings
            onTourRequested: {
                close()
                const i = root.islandInUse()
                if (i)
                    i.startTour()
            }
        }
    }

    MprisPlayers { id: mpris }

    SoundSource {
        id: soundSource
        monitorOutput: prefs.style.liveBars && root.islands.some(i => i.wantsLevel)
    }

    ClipboardHistory { id: clipboardHistory }

    NotesStore { id: notesStore }

    TodoStore { id: todoStore }

    NotificationLog { id: notificationLog }

    NotificationHistory {
        id: historyStore
        items: notificationLog.items
        lastSeen: prefs.history.lastSeen
        settings: ({ save: prefs.history.save, system: prefs.history.system, apps: prefs.history.apps, others: prefs.history.others,
                     off: L.toList(prefs.history.off), days: prefs.history.days })
        apps: L.parseKnownApps(prefs.history.known)
        onItemsEdited: items => notificationLog.save(items)
        onAppsEdited: apps => prefs.history.known = JSON.stringify(apps)
        onLastSeenChanged: prefs.history.lastSeen = lastSeen
        Component.onCompleted: prune()
    }

    NotificationWatcher {
        id: notificationWatcher
        onNotified: n => {
            // Saved before the pop-up switch: history keeps notifications even with island pop-ups off.
            historyStore.add(n)
            if (!prefs.show.notifications)
                return
            PlasmaSettings.hidePopupsFor(n.desktopEntry)
            if (!root.busy && !SystemStatus.dndActive(root.anyFullScreen))
                root.alert(Object.assign({ kind: "notification" }, n), 5000)
        }
    }

    BluetoothWatcher {
        id: btWatcher
        onDeviceChanged: d => {
            // AirPods' battery comes another way (PodsLink), a moment earlier.
            const known = root.devices.find(k => k.id === d.path)
            if (prefs.show.devices && !root.busy)
                root.alert(Object.assign({ kind: "device" }, d, d.battery < 0 && known ? { battery: known.battery } : {}), 4000)
        }
    }

    // The battery of wireless devices, from wherever each one tells it.
    readonly property var podsDevice: btWatcher.devices.find(d => d.pods) || null
    readonly property var devices: L.deviceList(btWatcher.devices, podsLink.state, logitech.devices, podsLink.settings)
    PodsLink {
        id: podsLink
        address: prefs.devices.read && root.podsDevice ? root.podsDevice.pods : ""
    }
    LogitechReceiver {
        id: logitech
        saved: L.savedMice(prefs.devices.mice)
        enabled: prefs.devices.read
    }
    // AirPods and mice report changes by themselves; this is for a mouse that stays quiet, and to be
    // up to date while the Devices tab shows.
    Timer {
        interval: root.devicesWatched ? 30000 : 600000
        repeat: true
        running: prefs.devices.read
        onTriggered: logitech.refresh()
    }
    readonly property bool devicesWatched: islands.some(i => i.devicesWatched)
    onDevicesWatchedChanged: if (devicesWatched && prefs.devices.read) logitech.refresh()
    // Which low levels were told already (see L.lowDevices).
    property var lowTold: ({})
    readonly property var lowLevels: L.lowLevels(prefs.devices.lowLevels)
    onDevicesChanged: {
        const r = L.lowDevices(devices, prefs.show.deviceLow ? lowLevels : [], lowTold)
        lowTold = r.told
        for (const a of r.alerts)
            queueAlert({ kind: "device", low: true, connected: true, name: a.name, icon: a.icon, battery: a.battery }, 6000)
    }

    JobWatcher {
        enabled: prefs.show.jobs
        onUpdated: (key, props) => jobsModel.update(key, props)
        onEnded: (key, code, error) => jobsModel.end(key, code, error)
        onOwnerGone: sender => jobsModel.dropSender(sender)
    }

    JobsModel {
        id: jobsModel
        onFinished: job => {
            if (!SystemStatus.dndActive(root.anyFullScreen))
                root.queueAlert({ kind: "job", ok: true, title: L.jobDoneTitle(job), body: job.name, folder: job.folder }, 4000)
        }
        onFailed: (job, error) => root.queueAlert({ kind: "job", ok: false, title: L.jobFailTitle(job), body: job.name + (error ? " · " + error : ""), folder: job.folder }, 4000)
    }
    readonly property bool jobsOn: prefs.show.jobs
    onJobsOnChanged: if (!jobsOn) jobsModel.clear()

    // Every alert goes through here, to each screen whose panel is closed. Over a full-screen app only the kinds chosen in Settings show.
    FullScreenWatcher {
        id: fullScreen
        takeOver: true
        enabled: true
    }
    // Clicking into another app leaves the panel open, but gives that app the keyboard.
    Connections {
        target: fullScreen
        function onCurrentChanged() { root.focusScreen = fullScreen.current }
        function onSwitched() {
            root.focusScreen = fullScreen.current
            for (const i of root.islands)
                i.focusLeft()
        }
    }
    PanelShortcut {
        // One that already shows is the one meant, whichever screen is in use.
        onPeekActivated: act(i => i.peekedByKeyboard, i => i.peekFromKeyboard())
        // Open on another screen than the one in use: it moves over (opening one closes the others).
        onActivated: act(null, i => i.toggleFromKeyboard())
        onClipboardActivated: act(null, i => i.openTabFromKeyboard("clipboard"))
        function act(showing, what) {
            const i = (showing && root.islands.find(showing)) || root.islandInUse()
            if (i)
                what(i)
        }
    }

    function alert(a, ms) {
        const f = prefs.fullScreen
        const over = L.fullScreenAllowed(a, { levels: f.levels, jobs: f.jobs, privacy: f.privacy, devices: f.devices, power: f.power,
                                              allNotifications: f.allNotifications, urgent: L.toList(f.urgent) })
        const free = windows.filter(w => !w.island.open && (over || !w.fullScreenHere))
        for (const w of free)
            w.island.showAlert(a, ms)
        return free.length > 0
    }

    // Job and privacy alerts wait while the panel is open or another alert is up, then play one by one.
    property var queuedAlerts: []
    function queueAlert(a, ms) {
        queuedAlerts = queuedAlerts.concat([{ alert: a, ms: ms }])
        flushAlerts()
    }
    // An earthquake goes ahead of any waiting ones.
    function urgentAlert(a, ms) {
        queuedAlerts = [{ alert: a, ms: ms }].concat(queuedAlerts)
        flushAlerts()
    }
    function flushAlerts() {
        if (!queuedAlerts.length || busy || islands.some(i => i.alert !== null))
            return
        const next = queuedAlerts[0]
        queuedAlerts = queuedAlerts.slice(1)
        // A dropped one changes nothing that would flush the rest, so move on now.
        if (!root.alert(next.alert, next.ms))
            flushAlerts()
    }

    // An alert per app that starts using the mic or camera. Before levelsReady, apps already
    // recording at startup are only remembered.
    property var lastMic: []
    property var lastCamera: []
    function privacyAlerts(now, last, device) {
        if (levelsReady && prefs.show.privacy && !root.busy)
            for (const app of L.newApps(last, now))
                queueAlert({ kind: "privacy", app: app, device: device }, 3000)
        return now
    }
    Connections {
        target: soundSource
        function onRecordersChanged() { root.lastMic = root.privacyAlerts(soundSource.recorders, root.lastMic, "microphone") }
    }
    Connections {
        target: cameraWatcher
        function onAppsChanged() { root.lastCamera = root.privacyAlerts(cameraWatcher.apps, root.lastCamera, "camera") }
    }

    UpdatesWatcher {
        id: updatesWatcher
        enabled: prefs.idle.mode === "glances" && prefs.idle.updates
    }

    CameraWatcher {
        id: cameraWatcher
        enabled: prefs.show.privacy
    }

    // Plasma's Caps Lock and Num Lock boxes go with its other on-screen boxes when levels are on, so these take their place.
    CapsLockWatcher {
        id: capsLockWatcher
        enabled: prefs.show.levels
        onCapsLockPressed: if (root.levelsReady && !root.busy)
            root.alert({ kind: "capslock", on: on }, 1500)
        onNumLockPressed: if (root.levelsReady && !root.busy)
            root.alert({ kind: "numlock", on: numLock }, 1500)
    }

    // Plasma's own box and popups go away while the island shows the same thing.
    readonly property bool islandLevels: prefs.show.levels
    readonly property bool islandNotifications: prefs.show.notifications
    onIslandLevelsChanged: PlasmaSettings.setOsdEnabled(!islandLevels)
    onIslandNotificationsChanged: PlasmaSettings.setPopupsEnabled(!islandNotifications)

    // Volume reports a burst of changes while the sound devices load at startup.
    property bool levelsReady: false
    Timer {
        interval: 3000
        running: true
        onTriggered: root.levelsReady = true
    }
    // Not shown for the first reading at startup, only for a real plug or unplug.
    readonly property bool plugged: SystemStatus.charging
    onPluggedChanged: if (levelsReady && prefs.show.power && !root.busy)
        root.alert({ kind: "power", value: SystemStatus.battery, plugged: plugged }, 3000)
    // Internet check: Arch's NetworkManager test page, once a minute while Wi-Fi is on. NetworkManager's
    // own check is often switched off, and then it calls any Wi-Fi link "full" internet.
    property int netFails: 0
    property var netRequest: null
    Timer {
        interval: 60000
        repeat: true
        triggeredOnStart: true
        running: prefs.show.internet && SystemStatus.wifi
        onRunningChanged: if (!running) root.netFails = 0
        onTriggered: {
            // A request still hanging after a minute counts as a miss.
            if (root.netRequest)
                root.netRequest.abort()
            const xhr = new XMLHttpRequest()
            root.netRequest = xhr
            xhr.onreadystatechange = function() {
                if (xhr.readyState !== XMLHttpRequest.DONE)
                    return
                if (root.netRequest === xhr)
                    root.netRequest = null
                const r = L.netCheck(root.netFails, xhr.status === 200 && xhr.responseText.trim() === "NetworkManager is online")
                root.netFails = r.fails
                if (r.alert)
                    root.queueAlert({ kind: "internet", online: r.alert === "up" }, r.alert === "up" ? 2500 : 4000)
            }
            xhr.open("GET", "http://ping.archlinux.org/nm-check.txt")
            xhr.send()
        }
    }

    property bool diskWarned: false
    Timer {
        interval: 10 * 60000
        repeat: true
        triggeredOnStart: true
        running: prefs.show.disk
        onTriggered: {
            const used = SystemStatus.diskUsedPercent()
            const r = L.diskCheck(used, root.diskWarned)
            root.diskWarned = r.warned
            if (r.alert)
                root.queueAlert({ kind: "disk", value: used }, 5000)
        }
    }

    // Headphones or Bluetooth audio going away: pause every player, so the music doesn't carry on
    // out of the speakers. Unplugging wired ones can change the port on the same sink, or the sink.
    readonly property var outputDevice: soundSource.defaultOutput
    readonly property bool privateOutput: outputDevice !== null && L.privateOutput(outputDevice.name,
        outputDevice.ports && outputDevice.ports.length ? outputDevice.ports[outputDevice.activePortIndex].name : "",
        outputDevice.properties ? outputDevice.properties["device.form_factor"] : "")
    onPrivateOutputChanged: if (!privateOutput && levelsReady && prefs.behaviour.pauseOnUnplug)
        for (const p of mpris.list)
            if (p.playbackStatus === L.Status.Playing)
                p.Pause()

    // Memory at 90% (again after under 80%), and the processor at 95°C for a whole minute (again
    // after under 85°C). Read every 15 seconds; both are small files the kernel keeps.
    property bool memoryWarned: false
    property bool heatWarned: false
    property var lastTemps: []
    Timer {
        interval: 15000
        repeat: true
        running: prefs.show.memory || prefs.show.heat
        onTriggered: {
            if (prefs.show.memory) {
                const used = SystemStatus.memoryUsedPercent()
                const m = L.levelCheck(used, root.memoryWarned, 90, 80)
                root.memoryWarned = m.warned
                if (m.alert)
                    root.queueAlert({ kind: "memory", value: used }, 6000)
            }
            const t = prefs.show.heat ? SystemStatus.cpuTemperature() : -1
            if (t < 0)
                return
            root.lastTemps = root.lastTemps.concat([t]).slice(-4)
            // The coolest of the last 4 readings: a minute of heat, not a short spike.
            const h = L.levelCheck(root.lastTemps.length < 4 ? 0 : Math.min(...root.lastTemps), root.heatWarned, 95, 85)
            root.heatWarned = h.warned
            if (h.alert)
                root.queueAlert({ kind: "heat", value: t }, 6000)
        }
    }

    // A reminder 5 minutes before each timed calendar event; clicking it joins the meeting, if there's a link.
    property var firedEvents: []
    Timer {
        interval: 30000
        repeat: true
        triggeredOnStart: true
        running: prefs.show.events && calendarSource.configured
        onTriggered: {
            const r = L.eventReminder(calendarSource.upNext(3), Date.now(), root.firedEvents)
            if (!r)
                return
            root.firedEvents = root.firedEvents.concat([r.id]).slice(-20)
            if (!SystemStatus.dndActive(root.anyFullScreen))
                root.queueAlert({ kind: "event", title: r.title, time: "in " + r.minutes + " min", link: r.link }, 8000)
        }
    }

    // Earthquakes felt near you, from BMKG's public list; Indonesia only. It's fetched whole, so
    // BMKG never learns where you are.
    property var firedQuakes: []
    Timer {
        interval: 2 * 60000
        repeat: true
        triggeredOnStart: true
        running: prefs.show.quakes && weatherSource.country === "ID" && !isNaN(weatherSource.latitude)
        onTriggered: {
            const xhr = new XMLHttpRequest()
            xhr.onreadystatechange = function() {
                if (xhr.readyState !== XMLHttpRequest.DONE || xhr.status !== 200)
                    return
                let list = []
                try { list = JSON.parse(xhr.responseText).Infogempa.gempa } catch (e) { return }
                for (const q of L.nearbyQuakes(list, weatherSource.latitude, weatherSource.longitude, Date.now(), root.firedQuakes)) {
                    root.firedQuakes = root.firedQuakes.concat([q.id]).slice(-30)
                    root.urgentAlert({ kind: "quake", magnitude: q.magnitude, km: q.km, place: q.place,
                                       link: "https://www.bmkg.go.id/gempabumi/gempabumi-dirasakan" }, 8000)
                }
            }
            xhr.open("GET", "https://data.bmkg.go.id/DataMKG/TEWS/gempadirasakan.json")
            xhr.send()
        }
    }

    // A VPN coming up or dropping; the ones already up at startup are only remembered.
    property var lastVpns: []
    readonly property var vpns: SystemStatus.vpns
    onVpnsChanged: {
        if (levelsReady && prefs.show.vpn) {
            for (const name of L.newApps(lastVpns, vpns))
                queueAlert({ kind: "vpn", name: name, on: true }, 3000)
            for (const name of L.newApps(vpns, lastVpns))
                queueAlert({ kind: "vpn", name: name, on: false }, 4000)
        }
        lastVpns = vpns
    }

    function showLevel(kind, value, muted) {
        if (levelsReady && prefs.show.levels && !root.busy)
            root.alert({ kind: kind, value: value, muted: muted }, 1500)
    }
    Connections {
        target: soundSource.defaultOutput
        function onVolumeChanged() { root.showLevel("volume", soundSource.defaultOutput.volume / 65536 * 100, soundSource.defaultOutput.muted) }
        function onMutedChanged() { root.showLevel("volume", soundSource.defaultOutput.volume / 65536 * 100, soundSource.defaultOutput.muted) }
    }

    TimerModel {
        id: timerModel
        onFinished: Notifier.timerDone()
        onPhaseFinished: (ended, next) => {
            const m = L.pomodoroMessage(ended, next, next === "work" ? workMinutes : next === "longBreak" ? longBreakMinutes : breakMinutes)
            Notifier.timerDone(m.title, m.body)
        }
    }

    DeviceLocation {
        id: deviceLocation
        active: prefs.weather.deviceLocation && prefs.weather.city === ""
    }

    WeatherSource {
        id: weatherSource
        locating: deviceLocation.locating
        position: deviceLocation.position
        override: prefs.weather.city !== ""
            ? { latitude: prefs.weather.latitude, longitude: prefs.weather.longitude, city: prefs.weather.city, country: prefs.weather.country }
            : null
        fahrenheit: prefs.weather.fahrenheit
        onLocated: (lat, lon, countryCode) => {
            if (countryCode)
                prefs.weather.lastCountry = countryCode
            if (prefs.weather.city && !prefs.weather.country && countryCode)
                prefs.weather.country = countryCode
        }
    }

    // The country the weather is for, or the last one known.
    readonly property string placeCountry: (prefs.weather.city !== "" ? prefs.weather.country : "") || weatherSource.country || prefs.weather.lastCountry

    // Public holidays and festivals, from Google's calendar for the chosen country.
    readonly property string holidayCountry: L.holidayCountry(prefs.calendar.holidays, Qt.locale().name, root.placeCountry)
    CalendarSource {
        id: holidaySource
        urls: root.holidayCountry ? [L.holidayUrl(root.holidayCountry)] : []
        refreshMinutes: 24 * 60
    }

    CalendarSource {
        id: calendarSource
        urls: L.toList(prefs.calendar.icsUrls).filter(u => !L.toList(prefs.calendar.disabled).includes(u))
        refreshMinutes: prefs.calendar.refreshMinutes
    }

    LyricsSource {
        id: lyricsSource
        enabled: prefs.behaviour.lyrics
        preferTraditional: prefs.behaviour.preferTraditional
        // The pill asks too, while it shows the current line in place of the title.
        wantedPill: root.islands.some(i => i.wantsLyrics)
        off: L.toList(prefs.behaviour.lyricSourcesOff)
        artist: source.player ? source.player.artist || "" : ""
        title: source.player ? source.player.track || "" : ""
        album: source.player ? source.player.album || "" : ""
        lengthUs: source.player ? source.player.length || 0 : 0
    }

    CoverColor {
        id: coverColor
        source: prefs.style.coverTint ? source.artUrl : ""
    }

    PlayerSource {
        id: source
        players: mpris.list
        pauseTimeoutMs: prefs.behaviour.pausedMinutes * 60000
        coverLookup: prefs.behaviour.coverLookup
    }

    // A song starting over (repeat one, previous) seeks to 0, which Plasma doesn't pass on when its
    // copy of the position already reads 0; the player's own Seeked signal is taken straight.
    Connections {
        target: MprisSeeks
        function onSeeked(identity, title, position) {
            if (source.player && source.player.identity === identity && (source.player.track || "") === title)
                for (const i of root.islands)
                    i.songClock.moveTo(position)
        }
        // A new song can take a moment to start after it says it's at 0:00, and a player can stall,
        // so the counted time is checked against the player's own while it's shown. Smaller
        // differences are left alone, so the time never twitches.
        function onPositionRead(identity, title, position) {
            if (source.player && source.player.identity === identity && (source.player.track || "") === title)
                for (const i of root.islands)
                    if (Math.abs(i.songClock.value - position) > 250000)
                        i.songClock.moveTo(position)
        }
    }
    Timer {
        interval: 2000
        repeat: true
        triggeredOnStart: true
        running: root.islands.some(i => i.songClock.active && i.songClock.player !== null)
        onTriggered: if (source.player) MprisSeeks.askPosition(source.player.identity || "", source.player.track || "")
    }

    Instantiator {
        id: windowMaker
        model: screenModel
        onObjectAdded: root.listWindows()
        onObjectRemoved: Qt.callLater(root.listWindows)
        delegate: Window {
            id: win

            required property string name
            readonly property Island island: island
            readonly property bool fullScreenHere: fullScreen.fullScreens.includes(name)

            width: 900
            // Open, room for a Home tab rearranged into tall columns; the rest is see-through and takes no
            // clicks. Otherwise only what a pill, its menu and most alerts need: every row costs graphics
            // memory, and is drawn again by KWin with each frame.
            height: tall ? 620 : low
            readonly property int low: 240
            readonly property bool wantsTall: island.open || Math.max(island.size.h, island.height) > low - 40
            property bool tall: false
            onWantsTallChanged: {
                if (wantsTall)
                    tall = true
                else
                    getLow.restart()
            }
            Timer {
                id: getLow
                // Not between a close and the next open, which would resize it twice for nothing.
                interval: 1500
                onTriggered: win.tall = win.wantsTall
            }
            visible: false
            color: "transparent"
            flags: Qt.FramelessWindowHint
            Component.onCompleted: {
                InputRegion.prepare(win, name)
                InputRegion.setReserved(win, reserved)
                updateInputRegion()
                updateBlur()
                // Plasma's edit mode puts its toolbar where the island sits.
                visible = Qt.binding(() => !SystemStatus.editMode)
            }
            onVisibleChanged: {
                if (!visible)
                    island.open = false
                updateInputRegion()
                updateBlur()
            }

            property bool traceFrame: false
            onFrameSwapped: if (traceFrame) {
                traceFrame = false
                root.traceStep("first frame drawn")
            }

            // The island's own rectangle, or while it's folded away from a window, the strip at the top edge
            // that brings it back (and, once back, everything from the edge down to its bottom).
            readonly property rect inputArea: !island.edgeReveal ? island.inputRect
                : island.tucked ? Qt.rect(edgeStrip.x, 0, edgeStrip.width, edgeStrip.height)
                : Qt.rect(island.x, 0, island.width, island.y + island.height)
            onInputAreaChanged: updateInputRegion()
            // The pin's latch sits outside the panel.
            readonly property rect latchArea: island.latchRect
            onLatchAreaChanged: updateInputRegion()
            function updateInputRegion() {
                InputRegion.set(win, inputArea, latchArea)
            }
            function updateBlur() {
                InputRegion.setBlur(win, island.inputRect, island.blurRadius, island.blurTopRadius, island.blurEar, island.blurBehind && island.translucent && island.height > 0.5)
            }

            // The room windows leave at the top. A Plasma panel up there already makes them leave some, and
            // asking for more would push the island below it.
            readonly property int reserved: root.visibilityMode === "always" && !root.hiddenByUser && !fullScreen.panels.includes(name) ? island.barHeight + 6 : 0
            onReservedChanged: InputRegion.setReserved(win, reserved)
            // Clicked into again: the keys are the panel's once more.
            onActiveChanged: if (active) {
                island.keyboardAway = false
                root.focusScreen = name
            }

            // The top-edge strip that brings back an island folded away from a window.
            Item {
                id: edgeStrip
                // Still there under the panel that a drag opened, until the drag has reached that.
                visible: island.edgeReveal || island.openedByDrag
                anchors.horizontalCenter: island.horizontalCenter
                y: 0
                width: Math.max(island.sliverWidth, island.width)
                height: island.tucked ? 4 : island.y + 4
                HoverHandler {
                    id: edgeHover
                    enabled: island.edgeReveal
                    onHoveredChanged: if (hovered) island.revealForAMoment()
                }
                DropArea {
                    id: edgeDrop
                    anchors.fill: parent
                    onEntered: drag => drag.accepted = drag.hasUrls
                    onDropped: drop => island.addToShelf(drop.urls.map(u => String(u)))
                }
            }
            Island {
                id: island
                edgeHovered: edgeHover.hovered
                anchors.horizontalCenter: parent.horizontalCenter
                // The pill floats a little below the screen edge.
                y: 6 * island.pillAmount
                pill: prefs.style.look === "pill"
                palette.accent: prefs.style.accent
                player: source.player
                playerChoices: source.choices
                onPlayerPicked: p => source.pin(p)
                onVolumeStep: steps => {
                    const out = soundSource.defaultOutput
                    if (!out)
                        return
                    const v = L.volumeAfterSteps(out.volume, steps, 65536)
                    const muted = L.mutedAfter(v, out.muted, steps > 0)
                    out.volume = v
                    if (muted !== out.muted)
                        out.muted = muted
                }
                artUrl: source.artUrl
                lightTheme: prefs.style.theme === "light" || (prefs.style.theme === "system" && Kirigami.Theme.backgroundColor.hslLightness > 0.5)
                customColor: prefs.style.color || "transparent"
                fillOpacity: L.islandOpacity(prefs.style.opacity, prefs.style.translucent) / 100
                blurBehind: prefs.style.translucent
                onBlurRadiusChanged: win.updateBlur()
                onBlurTopRadiusChanged: win.updateBlur()
                onBlurEarChanged: win.updateBlur()
                onTranslucentChanged: win.updateBlur()
                onBlurBehindChanged: win.updateBlur()
                audioLevel: prefs.style.liveBars ? soundSource.outputLevel : -1
                pillLyrics: prefs.behaviour.pillLyrics
                pinned: prefs.behaviour.pinned
                onPinPicked: on => prefs.behaviour.pinned = on
                edgeDrag: edgeDrop.containsDrag
                musicLyrics: prefs.behaviour.musicLyrics
                onMusicLyricsPicked: on => prefs.behaviour.musicLyrics = on
                coverTinted: coverColor.valid
                coverTint: coverColor.valid ? coverColor.color : "transparent"
                timer: timerModel
                weather: weatherSource
                calendar: calendarSource
                sound: soundSource
                micApps: prefs.show.privacy ? soundSource.recorders : []
                jobs: jobsModel.summary
                cameraApps: cameraWatcher.apps
                onNotificationClicked: (entry, origin) => WindowActivator.activate(entry, WindowActivator.originHint(origin), true)
                onNotificationAction: (serverId, key, entry, origin) => {
                    notificationWatcher.invokeAction(serverId, key)
                    // The app gets the click but can't raise itself on Wayland; bring its window forward
                    // once it has switched to the right tab or chat.
                    if (key === "default" && entry)
                        Qt.callLater(() => activateLater.activateSoon(entry, origin))
                }
                onLinkRequested: url => Qt.openUrlExternally(url)
                onDiskUsageRequested: SystemStatus.openDiskUsage()
                clipboard: clipboardHistory
                notes: notesStore
                todos: todoStore
                lyrics: lyricsSource
                holidays: holidaySource
                observances: prefs.calendar.observances
                onTodoDone: id => todoStore.setDone(id, true)
                history: historyStore
                newNotifications: historyStore.newCount
                onNotificationsLeft: historyStore.leave()
                links: L.parseLinks(prefs.tools.links)
                colors: L.toList(prefs.tools.colors)
                onColorPickRequested: SystemStatus.pickColor()
                onCopyRequested: text => clipboardHistory.copyText(text)
                focus: true
                onWantsKeyboardChanged: InputRegion.setKeyboard(win, wantsKeyboard, keyboardExclusive)
                onKeyboardExclusiveChanged: InputRegion.setKeyboard(win, wantsKeyboard, keyboardExclusive)
                barHeight: prefs.shape.height
                idleWidth: prefs.shape.idleWidth
                compactWidth: prefs.shape.compactWidth
                cornerRadius: prefs.shape.radius
                earSize: prefs.shape.ears
                cycleInterval: prefs.behaviour.cycleSeconds * 1000
                swipeHold: prefs.behaviour.swipeHoldSeconds * 1000
                peekMs: prefs.behaviour.peekSeconds * 1000
                openOnHover: prefs.behaviour.openOnHover
                quickHidden: L.toList(prefs.quickButtons.hidden)
                tabOrder: L.toList(prefs.layout.tabs)
                hiddenTabs: L.toList(prefs.layout.hiddenTabs)
                buttonOrder: L.toList(prefs.layout.buttons)
                homeOrder: L.toList(prefs.layout.home)
                onArranged: (what, order) => prefs.layout[what] = order
                panelTime: prefs.panel.time
                panelDate: prefs.panel.date
                hour12: prefs.panel.hour12
                battery: SystemStatus.battery
                charging: SystemStatus.charging
                batteryState: SystemStatus.batteryState
                batteryMinutes: SystemStatus.batteryMinutes
                idleMode: prefs.idle.mode
                glances: ({ events: prefs.idle.events, battery: prefs.idle.battery, time: prefs.idle.time, weather: prefs.idle.weather, updates: prefs.idle.updates, todo: prefs.idle.todo, meetings: prefs.show.meetings })
                updates: updatesWatcher.count
                updatePackages: updatesWatcher.packages
                devices: root.devices
                mainDevice: prefs.devices.main
                receiverBlocked: logitech.blocked
                onDeviceSettingPicked: (id, key, value) => {
                    const d = root.devices.find(k => k.id === id)
                    if (!d)
                        return
                    if (d.pods) {
                        podsLink.set(key, value)
                        return
                    }
                    prefs.devices.mice = L.saveMouse(prefs.devices.mice, d.model, key, value)
                    logitech.set(id, key, value)
                }
                onMainDevicePicked: id => prefs.devices.main = id
                onUpgradeRequested: updatesWatcher.upgrade()
                idleAnimation: prefs.idle.animation || "builtin:aurora"
                animateOnHoverOnly: prefs.idle.animateOnHoverOnly
                userIdle: SystemStatus.userIdle
                onSettingsRequested: root.showSettings()
                onTourFinished: prefs.behaviour.tourSeen = true
                dnd: SystemStatus.dnd
                onMenuAction: key => {
                    if (key === "dnd-hour") {
                        SystemStatus.setDnd(true)
                        dndHour.restart()
                    } else if (key === "dnd-off") {
                        dndHour.stop()
                        SystemStatus.setDnd(false)
                    } else if (key === "hide-hour") {
                        root.hiddenByUser = true
                        hideHour.restart()
                    } else if (key === "show") {
                        root.hiddenByUser = false
                    } else if (key === "settings") {
                        root.showSettings()
                    }
                }
                onPressedForTrace: root.traceStep("click")
                onPanelReady: {
                    root.traceStep("panel built")
                    win.traceFrame = root.trace
                }
                // One shelf for all screens, whichever one changes it.
                shelf: root.shelf
                onShelfChanged: if (root.shelf !== shelf) root.shelf = shelf
                // Dismissed here is dismissed on the other screens too, except under the pointer.
                property var lastAlert: null
                onAlertChanged: {
                    const gone = alert === null ? lastAlert : null
                    lastAlert = alert
                    if (gone)
                        for (const i of root.islands)
                            if (i !== island && i.alert === gone && !i.hovered)
                                i.alert = null
                    root.flushAlerts()
                }
                onOpenChanged: if (open) {
                    root.traceStep("open")
                    // One panel at a time: it moves to the screen it's opened on.
                    root.closePanels(island)
                    root.focusScreen = win.name
                    // Opening the panel (Meta+N) brings a hidden island back.
                    root.hiddenByUser = false
                    SystemStatus.refresh()
                    calendarSource.refreshIfStale()
                } else {
                    giveBack.restart()
                    releaseMemory.restart()
                    root.flushAlerts()
                }
                // The clicks' area follows by itself (inputArea). Once each per frame while the island resizes.
                onInputRectChanged: win.updateBlur()
                hiddenByUser: root.hiddenByUser
                coveredByFullScreen: win.fullScreenHere
                coveredByWindow: root.visibilityMode === "autohide" || (root.visibilityMode === "dodge" && fullScreen.covered.includes(win.name))
                onWantsFrontChanged: InputRegion.setLayer(win, wantsFront)
            }
            Connections {
                target: root
                function onShelfChanged() { if (island.shelf !== root.shelf) island.shelf = root.shelf }
            }
        }
    }

    // Once KWin has heard that the panel no longer wants the keyboard.
    Timer {
        id: giveBack
        interval: 80
        onTriggered: if (!root.islands.some(i => i.open)) WindowActivator.giveBack(fullScreen.lastWindow)
    }

    // The tour waits until startup's burst of alerts is over.
    Timer {
        interval: 4000
        running: !prefs.behaviour.tourSeen
        onTriggered: { const i = root.islandInUse(); if (i) i.startTour() }
    }

    Timer {
        id: activateLater
        interval: 200
        property string entry
        property string origin
        function activateSoon(e, o) {
            entry = e
            origin = o
            restart()
        }
        onTriggered: WindowActivator.activate(entry, WindowActivator.originHint(origin))
    }

    function showSettings() {
        if (!settingsWindow)
            settingsWindow = settingsComponent.createObject(root, { prefs: prefs, page: settingsPage }) // "prefs: prefs" up there would mean its own
        settingsWindow.show()
        settingsWindow.raise()
        settingsWindow.requestActivate()
    }
    // "Pause notifications for 1 hour" and "Hide for 1 hour" from the pill's menu.
    Timer {
        id: dndHour
        interval: 3600000
        onTriggered: SystemStatus.setDnd(false)
    }
    // Turned off elsewhere (Plasma's tray): the hour is over, so it can't end a later pause.
    Connections {
        target: SystemStatus
        function onChanged() { if (!SystemStatus.dnd) dndHour.stop() }
    }
    Timer {
        id: hideHour
        interval: 3600000
        onTriggered: root.hiddenByUser = false
    }

    // A backstop for the charge level; plugging in and pulling the charger arrive from UPower at once.
    Timer {
        interval: 20000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: SystemStatus.refreshBattery()
    }

    // Plasma's edit mode hides the island. It sends no change signal, so ask once a second.
    Timer {
        interval: 1000
        repeat: true
        running: true
        onTriggered: SystemStatus.refreshEditMode()
    }

    Connections {
        target: SystemStatus
        function onAboutToScreenshot() { root.closePanels() }
        function onColorPicked(hex) {
            prefs.tools.colors = L.pushColor(L.toList(prefs.tools.colors), hex)
            clipboardHistory.copyText(L.colorFormats(hex).hex)
            root.alert({ kind: "color", value: hex }, 2500)
        }
        function onBrightnessChanged(percent) { root.showLevel("brightness", percent, false) }
    }

    Component.onCompleted: {
        // The first To-Do version's list, moved over once.
        todoStore.importLegacy()
        syncScreens()
        PlasmaSettings.setOsdEnabled(!islandLevels)
        PlasmaSettings.setPopupsEnabled(!islandNotifications)
    }
}
