import QtQuick
import QtCore
import QtTest
import "../qml"
import "../qml/logic.js" as L

TestCase {
    id: tc
    name: "Prefs"

    property string file: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/island-prefs-test-" + Date.now() + ".conf"

    Component {
        id: prefsComp
        Prefs { location: tc.file }
    }

    function test_values_survive_restart() {
        const a = createTemporaryObject(prefsComp, tc)
        a.shape.height = 36
        a.calendar.icsUrls = ["https://a.example/x.ics", "https://b.example/y.ics"]
        a.quickButtons.hidden = ["lock"]
        // Settings writes changes to the file after a short delay.
        wait(700)
        const b = createTemporaryObject(prefsComp, tc)
        compare(b.shape.height, 36)
        compare(L.toList(b.calendar.icsUrls), ["https://a.example/x.ics", "https://b.example/y.ics"])
        compare(L.toList(b.quickButtons.hidden), ["lock"])
    }

    Component {
        id: oldComp
        Settings {
            category: "behaviour"
            property int peekSeconds
            property bool tourSeen
        }
    }
    // A config file from before a setting was added keeps what comes after it.
    function test_new_setting_leaves_the_others_alone() {
        const file = tc.file + "-older"
        const old = createTemporaryObject(oldComp, tc, { location: file })
        old.peekSeconds = 2
        old.tourSeen = true
        old.sync()
        wait(700)
        const p = createTemporaryObject(prefsComp, tc, { location: file })
        compare(p.behaviour.peekSeconds, 2)
        wait(700)
        const again = createTemporaryObject(prefsComp, tc, { location: file })
        compare(again.behaviour.peekSeconds, 2)
        verify(again.behaviour.tourSeen)
    }

    function test_full_screen_defaults() {
        const p = createTemporaryObject(prefsComp, tc, { location: tc.file + "-fs" })
        verify(p.fullScreen.levels)
        verify(p.fullScreen.jobs)
        verify(p.fullScreen.privacy)
        verify(p.fullScreen.devices)
        verify(p.fullScreen.power)
        verify(!p.fullScreen.allNotifications)
        compare(L.toList(p.fullScreen.urgent), [])
    }

    function test_layout_is_saved_and_reset() {
        const file = tc.file + "-layout"
        const p = createTemporaryObject(prefsComp, tc, { location: file })
        compare(L.toList(p.layout.tabs), [])
        p.layout.tabs = ["music", "home"]
        p.layout.home = ["music", "|", "clock", "|"]
        // Settings writes to the file after a short delay.
        wait(700)
        const again = createTemporaryObject(prefsComp, tc, { location: file })
        compare(L.toList(again.layout.tabs), ["music", "home"])
        compare(L.toList(again.layout.home), ["music", "|", "clock", "|"])
        p.reset()
        compare(L.toList(p.layout.tabs), [])
        compare(L.toList(p.layout.home), [])
    }

    function test_reset_keeps_last_country() {
        const p = createTemporaryObject(prefsComp, tc, { location: tc.file + "-country-reset" })
        compare(p.weather.country, "")
        compare(p.weather.lastCountry, "")
        p.weather.lastCountry = "TW"
        p.reset()
        compare(p.weather.lastCountry, "TW")
    }

    function test_reset_keeps_calendars() {
        const p = createTemporaryObject(prefsComp, tc)
        p.calendar.icsUrls = ["https://a.example/x.ics"]
        p.shape.idleWidth = 220
        p.behaviour.openOnHover = true
        p.reset()
        compare(p.shape.idleWidth, 180)
        compare(p.behaviour.openOnHover, false)
        compare(L.toList(p.calendar.icsUrls), ["https://a.example/x.ics"])
    }
}
