import QtQuick
import QtCore

QtObject {
    id: prefs

    // file: URL of the config file.
    required property string location

    readonly property var defaults: ({
        style: { look: "notch", accent: "#0a84ff", coverTint: true, liveBars: true, theme: "dark", translucent: false, color: "", opacity: -1 },
        shape: { height: 32, idleWidth: 180, compactWidth: 260, radius: 12, ears: 8 },
        behaviour: { cycleSeconds: 6, swipeHoldSeconds: 15, pausedMinutes: 5, openOnHover: false, coverLookup: true, lyrics: true, musicLyrics: true, pillLyrics: true, preferTraditional: true, dodgeWindows: false, visibility: "", allScreens: false, peekSeconds: 4, lyricSourcesOff: [], pauseOnUnplug: true },
        weather: { city: "", latitude: 0, longitude: 0, fahrenheit: false, country: "", deviceLocation: true },
        quickButtons: { hidden: [] },
        devices: { read: true, lowLevels: ["10", "5"], main: "", mice: "" },
        layout: { tabs: [], hiddenTabs: [], buttons: [], home: [] },
        panel: { time: true, date: true, hour12: false },
        show: { levels: true, notifications: true, privacy: true, devices: true, meetings: true, power: true, jobs: true, internet: true, disk: true, events: true, quakes: true, vpn: true, memory: true, heat: true, deviceLow: true },
        idle: { mode: "glances", events: true, battery: true, time: true, weather: true, updates: false, todo: true, animateOnHoverOnly: true },
        history: { save: true, days: 7, system: true, apps: true, others: true, off: [] },
        fullScreen: { levels: true, jobs: true, privacy: true, devices: true, power: true, allNotifications: false, urgent: [] }
    })

    // look: "notch" (joined to the top edge) or "pill" (floating below it).
    property Settings style: Settings {
        location: prefs.location
        category: "style"
        property string look: prefs.defaults.style.look
        property string accent: prefs.defaults.style.accent
        // Music controls take the cover's main colour.
        property bool coverTint: prefs.defaults.style.coverTint
        // The pill's level bars follow the sound instead of a loop.
        property bool liveBars: prefs.defaults.style.liveBars
        // "dark", "light" or "system" (follows Plasma's colour scheme).
        property string theme: prefs.defaults.style.theme
        // Blur what shows through when the island isn't fully opaque.
        property bool translucent: prefs.defaults.style.translucent
        // "" for the theme's colour, else "#rrggbb".
        property string color: prefs.defaults.style.color
        // Percent, 20..100; -1 until first set (see L.islandOpacity).
        property int opacity: prefs.defaults.style.opacity
    }

    property Settings shape: Settings {
        location: prefs.location
        category: "shape"
        property int height: prefs.defaults.shape.height
        property int idleWidth: prefs.defaults.shape.idleWidth
        property int compactWidth: prefs.defaults.shape.compactWidth
        property int radius: prefs.defaults.shape.radius
        property int ears: prefs.defaults.shape.ears
    }

    property Settings behaviour: Settings {
        location: prefs.location
        category: "behaviour"
        property int cycleSeconds: prefs.defaults.behaviour.cycleSeconds
        property int swipeHoldSeconds: prefs.defaults.behaviour.swipeHoldSeconds
        property int pausedMinutes: prefs.defaults.behaviour.pausedMinutes
        property bool openOnHover: prefs.defaults.behaviour.openOnHover
        property bool coverLookup: prefs.defaults.behaviour.coverLookup
        property bool lyrics: prefs.defaults.behaviour.lyrics
        // The lyrics box beside the player on the Music tab; its lyrics button changes this too.
        property bool musicLyrics: prefs.defaults.behaviour.musicLyrics
        // The pill shows the line being sung instead of the title.
        property bool pillLyrics: prefs.defaults.behaviour.pillLyrics
        // One of L.VISIBILITY; empty until it's picked, and then dodgeWindows, the switch from before, counts.
        property string visibility: prefs.defaults.behaviour.visibility
        // On every screen, or only the primary one.
        property bool allScreens: prefs.defaults.behaviour.allScreens
        property bool dodgeWindows: prefs.defaults.behaviour.dodgeWindows
        // How long Meta+N or the pointer at the top edge shows a folded-away pill.
        property int peekSeconds: prefs.defaults.behaviour.peekSeconds
        // Lyrics in traditional Chinese when a source has them.
        property bool preferTraditional: prefs.defaults.behaviour.preferTraditional
        // Lyrics sources turned off in Settings, by name (L.lyricSources).
        property var lyricSourcesOff: prefs.defaults.behaviour.lyricSourcesOff
        // Pause music when headphones or Bluetooth audio go away, so it doesn't move to the speakers.
        property bool pauseOnUnplug: prefs.defaults.behaviour.pauseOnUnplug
        // The first-run tour has been seen or skipped.
        property bool tourSeen: false
        // The panel stays open while other windows are used.
        property bool pinned: false
    }

    // Calendar links are not part of reset: they are the user's data, not a look.
    property Settings calendar: Settings {
        location: prefs.location
        category: "calendar"
        property var icsUrls: []
        property var disabled: []
        property int refreshMinutes: 15
        // A country key from L.HOLIDAY_COUNTRIES, "" for none, or "auto" (from the system language).
        property string holidays: "auto"
        // Festivals and religious days, besides public holidays.
        property bool observances: true
    }

    // An empty city means: find the location from the internet connection.
    property Settings weather: Settings {
        location: prefs.location
        category: "weather"
        property string city: prefs.defaults.weather.city
        property real latitude: prefs.defaults.weather.latitude
        property real longitude: prefs.defaults.weather.longitude
        property bool fahrenheit: prefs.defaults.weather.fahrenheit
        // ISO country code of the city picked in Settings, "" when found automatically.
        property string country: prefs.defaults.weather.country
        // The country last found, for the holidays at a start without internet. Kept on reset.
        property string lastCountry: ""
        // Ask the system's location service first; the IP address is the fallback.
        property bool deviceLocation: prefs.defaults.weather.deviceLocation
    }

    property Settings quickButtons: Settings {
        location: prefs.location
        category: "quickButtons"
        property var hidden: []
    }

    // read: ask AirPods and a Logi Bolt receiver for their batteries. lowLevels: the percentages to
    // warn at. main: the id of the device on the quick button; empty for the first one.
    property Settings devices: Settings {
        location: prefs.location
        category: "devices"
        property bool read: prefs.defaults.devices.read
        property var lowLevels: prefs.defaults.devices.lowLevels
        property string main: prefs.defaults.devices.main
        // L.saveMouse: what was set on each mouse.
        property string mice: prefs.defaults.devices.mice
    }

    // The user's order of the panel's tabs, quick buttons and Home cards ("|" between its columns),
    // as keys; empty for the default (L.TAB_KEYS, L.BUTTON_KEYS, L.HOME_KEYS).
    property Settings layout: Settings {
        location: prefs.location
        category: "layout"
        property var tabs: []
        // The tabs switched off, in any order.
        property var hiddenTabs: []
        property var buttons: []
        property var home: []
    }

    // The animation file is kept on reset, like calendar links: it's the user's own pick.
    property Settings idle: Settings {
        location: prefs.location
        category: "idle"
        property string mode: prefs.defaults.idle.mode
        property bool events: prefs.defaults.idle.events
        property bool battery: prefs.defaults.idle.battery
        property bool time: prefs.defaults.idle.time
        property bool weather: prefs.defaults.idle.weather
        property bool updates: prefs.defaults.idle.updates
        property bool todo: prefs.defaults.idle.todo
        property bool animateOnHoverOnly: prefs.defaults.idle.animateOnHoverOnly
        property string animation: ""
    }

    property Settings show: Settings {
        location: prefs.location
        category: "show"
        property bool levels: prefs.defaults.show.levels
        property bool notifications: prefs.defaults.show.notifications
        property bool privacy: prefs.defaults.show.privacy
        property bool devices: prefs.defaults.show.devices
        property bool meetings: prefs.defaults.show.meetings
        property bool power: prefs.defaults.show.power
        property bool jobs: prefs.defaults.show.jobs
        property bool internet: prefs.defaults.show.internet
        property bool disk: prefs.defaults.show.disk
        property bool events: prefs.defaults.show.events
        property bool quakes: prefs.defaults.show.quakes
        property bool vpn: prefs.defaults.show.vpn
        property bool memory: prefs.defaults.show.memory
        property bool heat: prefs.defaults.show.heat
        property bool deviceLow: prefs.defaults.show.deviceLow
    }

    // Notification history. off holds the keys of apps switched off. known is JSON text of the apps
    // seen so far, [{ key, name, icon, kind }]; it and lastSeen are data, so reset leaves them alone.
    property Settings history: Settings {
        location: prefs.location
        category: "history"
        property bool save: prefs.defaults.history.save
        property int days: prefs.defaults.history.days
        property bool system: prefs.defaults.history.system
        property bool apps: prefs.defaults.history.apps
        property bool others: prefs.defaults.history.others
        property var off: prefs.defaults.history.off
        property string known: "[]"
        property real lastSeen: 0
    }

    // What comes in front of a full-screen app. urgent holds notification keys (L.notifKey).
    property Settings fullScreen: Settings {
        location: prefs.location
        category: "fullScreen"
        property bool levels: prefs.defaults.fullScreen.levels
        property bool jobs: prefs.defaults.fullScreen.jobs
        property bool privacy: prefs.defaults.fullScreen.privacy
        property bool devices: prefs.defaults.fullScreen.devices
        property bool power: prefs.defaults.fullScreen.power
        property bool allNotifications: prefs.defaults.fullScreen.allNotifications
        property var urgent: prefs.defaults.fullScreen.urgent
    }

    // The user's own data, so reset leaves it alone. Links are JSON: [{ name, url }].
    property Settings tools: Settings {
        location: prefs.location
        category: "tools"
        property string links: "[]"
        property var colors: []
    }

    property Settings panel: Settings {
        location: prefs.location
        category: "panel"
        // The clock and date at the top of the open panel.
        property bool time: prefs.defaults.panel.time
        property bool date: prefs.defaults.panel.date
        // Times of day as 3:45 PM instead of 15:45, everywhere on the island.
        property bool hour12: prefs.defaults.panel.hour12
    }

    // A setting the file doesn't have yet makes Settings queue the whole group for saving while it's
    // still reading it, so those not read yet would be saved as their defaults. Saying that a group
    // changed, once all is read, queues it again as it is.
    Component.onCompleted: {
        for (const name in prefs) {
            const group = prefs[name]
            if (!(group instanceof Settings))
                continue
            const key = Object.keys(group).find(k => !["objectName", "category", "location"].includes(k) && typeof group[k + "Changed"] === "function")
            if (key)
                group[key + "Changed"]()
        }
    }

    function reset() {
        for (const group in defaults)
            for (const key in defaults[group])
                prefs[group][key] = defaults[group][key]
    }
}
