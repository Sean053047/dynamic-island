import QtQuick
import QtCore
import QtTest
import "../qml"
import "../qml/logic.js" as L

TestCase {
    id: tc
    name: "Settings"
    when: windowShown

    property string file: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/island-settings-test-" + Date.now() + ".conf"

    Component {
        id: prefsComp
        Prefs { location: tc.file }
    }
    Component {
        id: winComp
        // Tall enough that the whole Alerts page fits without scrolling.
        SettingsWindow { page: 2; visible: true; height: 1400 }
    }

    function make() {
        const prefs = createTemporaryObject(prefsComp, tc)
        prefs.history.known = JSON.stringify([{ key: "org.telegram.desktop", name: "Telegram", icon: "", kind: "apps" }])
        prefs.history.off = []
        prefs.history.apps = true
        prefs.history.save = true
        const win = createTemporaryObject(winComp, tc, { prefs: prefs })
        waitForRendering(win.contentItem)
        return { prefs, win }
    }

    function test_app_switch_edits_off_list() {
        const { prefs, win } = make()
        const box = findChild(win.contentItem, "historyApp-org.telegram.desktop")
        verify(box.checked)
        mouseClick(box)
        compare(L.toList(prefs.history.off), ["org.telegram.desktop"])
        verify(!box.checked)
        mouseClick(box)
        compare(L.toList(prefs.history.off), [])
    }

    function test_kind_off_disables_its_apps() {
        const { prefs, win } = make()
        const box = findChild(win.contentItem, "historyApp-org.telegram.desktop")
        verify(box.enabled)
        mouseClick(findChild(win.contentItem, "historyKind-apps"))
        compare(prefs.history.apps, false)
        verify(!box.enabled)
        prefs.history.apps = true
        mouseClick(findChild(win.contentItem, "historySave"))
        compare(prefs.history.save, false)
        verify(!box.enabled)
        verify(!findChild(win.contentItem, "historyKind-apps").enabled)
    }

    function test_urgent_app_switch() {
        const { prefs, win } = make()
        prefs.fullScreen.urgent = []
        prefs.fullScreen.allNotifications = false
        const box = findChild(win.contentItem, "urgentApp-org.telegram.desktop")
        verify(!box.checked)
        mouseClick(box)
        compare(L.toList(prefs.fullScreen.urgent), ["org.telegram.desktop"])
        prefs.fullScreen.allNotifications = true
        verify(!box.enabled)
    }

    function test_music_lyrics_switch() {
        const { prefs, win } = make()
        win.page = 1
        const menu = findChild(win.contentItem, "lyricsPlaces")
        prefs.behaviour.pillLyrics = true
        compare(menu.displayText, "All")
        menu.switched("musicLyrics", false)
        compare(prefs.behaviour.musicLyrics, false)
        compare(menu.displayText, "Pill")
        prefs.behaviour.musicLyrics = true
    }

    function test_panel_tabs() {
        const { prefs, win } = make()
        win.page = 6
        const box = k => findChild(win.contentItem, "showTab_" + k)
        verify(box("shelf").checked)
        box("shelf").toggle()
        box("shelf").toggled()
        compare(L.toList(prefs.layout.hiddenTabs), ["shelf"])
        box("shelf").toggle()
        box("shelf").toggled()
        compare(L.toList(prefs.layout.hiddenTabs), [])
        // The last one can't be turned off.
        prefs.layout.hiddenTabs = L.TAB_KEYS.filter(k => k !== "notes")
        verify(!box("notes").enabled)
        verify(box("home").enabled)
        prefs.layout.hiddenTabs = []
        // The quick buttons are on the same page.
        const quick = findChild(win.contentItem, "showButton_lock"), was = L.toList(prefs.quickButtons.hidden)
        prefs.quickButtons.hidden = []
        quick.toggle()
        quick.toggled()
        compare(L.toList(prefs.quickButtons.hidden), ["lock"])
        prefs.quickButtons.hidden = was
    }

    function test_visibility() {
        const { prefs, win } = make()
        prefs.behaviour.visibility = ""
        prefs.behaviour.dodgeWindows = true
        win.page = 1
        const menu = findChild(win.contentItem, "visibilityPicker")
        compare(menu.currentText, "Dodge windows")
        compare(menu.note, "Folds away while a window is under it")
        // Picked from the menu, whose options are only their names.
        mouseClick(menu)
        tryCompare(menu.popup, "opened", true)
        const option = findChild(menu.popup.contentItem, "option_always")
        compare(option.text, "Always visible")
        mouseClick(option)
        compare(prefs.behaviour.visibility, "always")
        compare(menu.currentText, "Always visible")
        prefs.behaviour.visibility = ""
        prefs.behaviour.dodgeWindows = false
    }

    function test_lyric_source_switch() {
        const { prefs, win } = make()
        prefs.behaviour.lyricSourcesOff = []
        win.page = 1
        waitForRendering(win.contentItem)
        const menu = findChild(win.contentItem, "lyricSources")
        compare(menu.displayText, "All")
        menu.popup.open()
        tryCompare(menu.popup, "opened", true)
        const box = findChild(menu.popup.contentItem, "option_lrcred")
        verify(box.checked)
        mouseClick(box)
        compare(L.toList(prefs.behaviour.lyricSourcesOff), ["lrcred"])
        // It stays open for the next one.
        verify(menu.popup.opened)
        verify(!box.checked)
        menu.popup.close()
        prefs.behaviour.lyrics = false
        verify(!menu.enabled)
        prefs.behaviour.lyrics = true
        prefs.behaviour.lyricSourcesOff = []
    }

    function test_keep_for_days() {
        const { prefs, win } = make()
        const box = findChild(win.contentItem, "historyDays")
        compare(box.currentValue, 7)
        prefs.history.days = 30
        compare(box.currentText, "30 days")
    }

    function test_search_finds_and_reveals_a_setting() {
        const { win } = make()
        const field = findChild(win.contentItem, "settingsSearch")
        mouseClick(field)
        keyClick(Qt.Key_L); keyClick(Qt.Key_O); keyClick(Qt.Key_G); keyClick(Qt.Key_I); keyClick(Qt.Key_N)
        compare(win.query, "login")
        const hit = win.results.find(r => r.label === "Start at login")
        verify(hit !== undefined)
        compare(hit.pageTitle, "General")
        const row = findChild(win.contentItem, "searchResult" + win.results.indexOf(hit))
        verify(row)
        mouseClick(row)
        compare(win.page, 8)
        compare(win.query, "")
    }

    function test_search_matches_words_in_any_order_and_page_names() {
        const { win } = make()
        win.query = "brightness volume"
        verify(win.results.some(r => r.pageTitle === "Alerts" && r.label.indexOf("Volume and brightness") === 0))
        // A page's name counts as part of each of its settings.
        win.query = "weather fahrenheit"
        verify(win.results.length > 0)
        verify(win.results.every(r => r.pageTitle === "Weather"))
    }

    function test_search_nothing_matches() {
        const { win } = make()
        win.query = "zzqx"
        compare(win.results.length, 0)
        verify(findChild(win.contentItem, "searchEmpty").visible)
        // One letter isn't a search yet.
        win.query = "a"
        compare(win.results.length, 0)
        verify(!findChild(win.contentItem, "searchEmpty").visible)
    }

    function test_search_reads_menus_and_explanations() {
        const { win } = make()
        win.query = "bmkg"
        compare(win.results.map(r => r.label), ["Earthquakes"])
        win.query = "sends artist"
        compare(win.results.map(r => r.label), ["Look up on iTunes"])
    }

    function test_weather_place() {
        const { prefs, win } = make()
        win.page = 5
        const menu = findChild(win.contentItem, "placePicker")
        prefs.weather.city = "Hsinchu"
        compare(menu.currentText, "A city I choose")
        menu.chosen("ip")
        compare(prefs.weather.city, "")
        compare(prefs.weather.deviceLocation, false)
        compare(menu.currentText, "IP address")
        // Nothing changes until a city is found.
        menu.chosen("city")
        compare(menu.currentText, "A city I choose")
        compare(prefs.weather.deviceLocation, false)
        menu.chosen("device")
        compare(prefs.weather.deviceLocation, true)
        compare(menu.currentText, "Location service")
    }

    function test_search_enter_opens_first_result() {
        const { win } = make()
        const field = findChild(win.contentItem, "settingsSearch")
        mouseClick(field)
        win.query = "tour"
        verify(win.results.length > 0)
        const first = win.results[0]
        keyClick(Qt.Key_Return)
        compare(win.page, first.page)
    }

    function test_cover_tint_switch() {
        const { prefs, win } = make()
        win.page = 0
        const box = findChild(win.contentItem, "coverTint")
        verify(box.checked)
        mouseClick(box)
        compare(prefs.style.coverTint, false)
    }

    function test_theme_settings() {
        const { prefs, win } = make()
        win.page = 0
        const picker = findChild(win.contentItem, "themePicker")
        compare(picker.currentValue, "dark")
        prefs.style.theme = "light"
        compare(picker.currentValue, "light")
        // The tests share one settings file; start from the defaults.
        prefs.style.translucent = false
        prefs.style.opacity = -1
        const box = findChild(win.contentItem, "translucent")
        verify(!box.checked)
        // Blur only matters once the island lets something show through.
        verify(!box.enabled)
        prefs.style.opacity = 70
        verify(box.enabled)
        mouseClick(box)
        compare(prefs.style.translucent, true)
    }

    function test_island_colour_and_opacity() {
        const { prefs, win } = make()
        win.page = 0
        prefs.style.color = ""
        verify(findChild(win.contentItem, "islandColor0").current)
        mouseClick(findChild(win.contentItem, "islandColor3"))
        compare(prefs.style.color, "#0b1f33")
        verify(findChild(win.contentItem, "islandColor3").current)
        mouseClick(findChild(win.contentItem, "islandColor0"))
        compare(prefs.style.color, "")
        // Opacity: unset shows 100%, or the old see-through 78%.
        prefs.style.opacity = -1
        prefs.style.translucent = false
        compare(findChild(win.contentItem, "islandOpacity").value, 100)
        prefs.style.translucent = true
        compare(findChild(win.contentItem, "islandOpacity").value, 78)
        // Without KWin's blur settings passed in, the strength row stays hidden.
        compare(findChild(win.contentItem, "blurStrength").visible, false)
    }

    function test_holiday_settings() {
        const { prefs, win } = make()
        win.page = 4
        const picker = findChild(win.contentItem, "holidayCountry")
        prefs.calendar.holidays = "auto"
        compare(picker.currentValue, "auto")
        prefs.calendar.holidays = "indian"
        compare(picker.currentText, "India")
        prefs.calendar.holidays = ""
        compare(picker.currentText, "None")
        compare(findChild(win.contentItem, "observances").enabled, false)
        prefs.calendar.holidays = "usa"
        compare(findChild(win.contentItem, "observances").enabled, true)
        prefs.calendar.holidays = "auto"
    }
}
