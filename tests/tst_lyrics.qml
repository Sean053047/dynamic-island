import QtQuick
import QtTest
import "../qml"

TestCase {
    id: tc
    name: "Lyrics"
    visible: true
    when: windowShown

    property var requests: []
    // url substring -> [err, data]
    property var answers: ({})

    Component {
        id: comp
        LyricsSource {
            enabled: true
            delayMs: 10
            artist: "Maroon 5"
            title: "Girls Like You"
            album: ""
            lengthUs: 235000000
            fetch: function(url, done, asText) {
                tc.requests.push(url)
                for (const k in tc.answers)
                    if (url.indexOf(k) >= 0) {
                        const a = tc.answers[k]
                        done(a[0], a[1])
                        return
                    }
                done(null, null)
            }
        }
    }

    Component {
        id: viewComp
        LyricsView {
            width: 400
            height: 200
            state: "synced"
            playing: true
            lines: Array.from({ length: 12 }, (x, i) => ({ ms: i * 10000, text: "Line " + i }))
        }
    }

    // Hidden, it makes no lines and doesn't move.
    function test_hidden_view_stands_still() {
        const v = createTemporaryObject(viewComp, tc, { visible: false })
        v.positionMs = 45000
        wait(100)
        verify(v.current < 4)
        verify(!findChild(v, "lyricLine0"))
        // Shown: at the sung line straight away.
        v.visible = true
        compare(v.current, 4)
        verify(findChild(v, "lyricLine4"))
        const list = findChild(v, "lyricsList")
        tryVerify(() => list.contentY > 0)
        v.visible = false
        const y = list.contentY
        v.positionMs = 85000
        wait(100)
        compare(v.current, 4)
        compare(list.contentY, y)
    }

    function middleOf(v, n) {
        const line = findChild(v, "lyricLine" + n)
        return line.mapToItem(v, 0, line.height / 2).y
    }

    function test_sung_line_is_white_and_in_the_middle() {
        const v = createTemporaryObject(viewComp, tc)
        v.positionMs = 45000
        const sung = findChild(v, "lyricText4"), next = findChild(v, "lyricText5")
        tryCompare(sung, "color", "#ffffff")
        verify(next.color.a < 0.5)
        tryVerify(() => Math.abs(middleOf(v, 4) - v.height / 2) < 2)
        // The song goes on: the next line takes over by itself, when it's due.
        v.positionMs = 49700
        compare(v.current, 4)
        tryCompare(v, "current", 5, 1000)
        tryCompare(next, "color", "#ffffff")
        tryVerify(() => Math.abs(middleOf(v, 5) - v.height / 2) < 2)
        // A report a little behind doesn't step back; a real jump does.
        v.positionMs = 49600
        compare(v.current, 5)
        v.positionMs = 5000
        compare(v.current, 0)
        tryVerify(() => Math.abs(middleOf(v, 0) - v.height / 2) < 2)
    }

    function test_click_on_a_line_seeks() {
        const v = createTemporaryObject(viewComp, tc)
        const asked = []
        v.seekRequested.connect(ms => asked.push(ms))
        v.positionMs = 45000
        // Before they have their places, all lines are at the top.
        tryVerify(() => middleOf(v, 5) > middleOf(v, 4) + 10)
        tryVerify(() => Math.abs(middleOf(v, 4) - v.height / 2) < 2)
        mouseClick(findChild(v, "lyricLine5"))
        compare(asked, [50000])
    }

    function test_reading_by_hand_holds_the_page() {
        const v = createTemporaryObject(viewComp, tc)
        v.positionMs = 45000
        tryVerify(() => Math.abs(middleOf(v, 4) - v.height / 2) < 2)
        const list = findChild(v, "lyricsList")
        // The keyboard cursor on a line, as the panel tells it.
        findChild(v, "lyricLine6").keyInside = true
        const y = list.contentY
        v.positionMs = 55000
        compare(v.current, 5)
        wait(600)
        compare(list.contentY, y)
        // After a while it goes on with the song.
        tryVerify(() => Math.abs(middleOf(v, 5) - v.height / 2) < 2, 6000)
    }

    // Only the LRCLIB requests, which come after the word-timed sources.
    function lrclibRequests() {
        return requests.filter(u => u.indexOf("lrclib.net") >= 0)
    }

    function make() {
        requests = []
        return createTemporaryObject(comp, tc)
    }

    function test_nothing_sent_unless_shown() {
        answers = {}
        const l = make()
        wait(50)
        compare(requests.length, 0)
        compare(l.state, "idle")
    }

    function test_synced_from_exact_lookup() {
        answers = { "/api/get": [null, { syncedLyrics: "[00:06.94]Spent 24 hours\n[00:14.21]You spent the weekend", plainLyrics: "x" }] }
        const l = make()
        l.wanted = true
        compare(l.state, "loading")
        tryCompare(l, "state", "synced")
        compare(l.lines.length, 2)
        compare(l.lines[0].text, "Spent 24 hours")
        compare(lrclibRequests().length, 1)
        verify(lrclibRequests()[0].indexOf("duration=235") > 0)
    }

    function test_falls_back_to_search() {
        answers = { "/api/search": [null, [{ artistName: "Maroon 5", trackName: "Girls Like You", duration: 236, plainLyrics: "Spent 24 hours" }]] }
        const l = make()
        l.wanted = true
        tryCompare(l, "state", "plain")
        compare(l.plain, "Spent 24 hours")
        compare(lrclibRequests().length, 2)
    }

    function test_none_found_is_cached() {
        answers = { "/api/search": [null, []] }
        const l = make()
        l.wanted = true
        tryCompare(l, "state", "none")
        l.wanted = false
        l.wanted = true
        compare(l.state, "none")
        wait(50)
        compare(lrclibRequests().length, 2)
    }

    function test_network_failure_not_cached() {
        answers = { "/api/get": ["HTTP 500", null], "/api/search": ["HTTP 500", null] }
        const l = make()
        l.wanted = true
        tryCompare(l, "state", "none")
        answers = { "/api/get": [null, { instrumental: true }] }
        l.wanted = false
        l.wanted = true
        tryCompare(l, "state", "instrumental")
    }

    function test_skipping_quickly_sends_only_the_last_song() {
        answers = { "/api/get": [null, { plainLyrics: "x" }] }
        const l = make()
        l.delayMs = 100
        l.wanted = true
        l.title = "One"
        l.title = "Two"
        l.title = "Three"
        tryCompare(l, "state", "plain")
        compare(lrclibRequests().length, 1)
        verify(lrclibRequests()[0].indexOf("track_name=Three") > 0)
        // The word-timed sources are asked for the last song only, too.
        compare(requests.filter(u => u.indexOf("getLyrics") >= 0).length, 1)
        verify(requests.every(u => u.indexOf("One") < 0 && u.indexOf("Two") < 0))
    }

    readonly property string ttml: '<tt><body><div><p begin="6.94" end="9.0"><span begin="6.94" end="7.5">Spent</span> <span begin="7.5" end="8.0">24</span> <span begin="8.0" end="9.0">hours</span></p></div></body></tt>'

    function test_word_timed_beats_lrclib() {
        answers = { "/getLyrics": [null, { ttml: ttml }], "/api/get": [null, { syncedLyrics: "[00:06.94]Spent 24 hours" }] }
        const l = make()
        l.wanted = true
        tryCompare(l, "state", "synced")
        compare(l.lines[0].words.length, 3)
        compare(l.lines[0].text, "Spent 24 hours")
        compare(lrclibRequests().length, 0)
    }

    function test_lrc_red_by_recording_code() {
        answers = {
            "lrc.red/search": [null, { hits: [{ isrc: "USUM71800001", title: "Girls Like You", artist: "Maroon 5", duration: 235.2 }] }],
            "lrc.red/s/USUM71800001.ttml": [null, ttml]
        }
        const l = make()
        l.wanted = true
        tryCompare(l, "state", "synced")
        compare(l.lines[0].words[2].text, "hours")
    }

    function test_sources_turned_off_are_not_asked() {
        answers = { "/getLyrics": [null, { ttml: ttml }], "/api/get": [null, { syncedLyrics: "[00:06.94]Spent 24 hours" }] }
        const l = make()
        l.off = ["betterlyrics", "lrcred"]
        l.wanted = true
        tryCompare(l, "state", "synced")
        verify(!l.lines[0].words)
        compare(requests.filter(u => u.indexOf("lrclib.net") < 0).length, 0)
    }

    function test_all_sources_off_finds_nothing() {
        answers = { "/api/get": [null, { syncedLyrics: "[00:06.94]Spent 24 hours" }] }
        const l = make()
        l.off = ["betterlyrics", "lrcred", "lrclib"]
        l.wanted = true
        tryCompare(l, "state", "none")
        compare(requests.length, 0)
        // Turning one back on asks again.
        l.off = ["betterlyrics", "lrcred"]
        tryCompare(l, "state", "synced")
    }

    function test_slow_word_source_gives_way_to_lrclib() {
        answers = { "/api/get": [null, { syncedLyrics: "[00:06.94]Spent 24 hours" }] }
        const l = createTemporaryObject(slowComp, tc)
        l.wanted = true
        tryCompare(l, "state", "synced")
        verify(!l.lines[0].words)
    }

    Component {
        id: slowComp
        LyricsSource {
            enabled: true
            delayMs: 10
            wordWaitMs: 100
            artist: "Maroon 5"
            title: "Girls Like You"
            lengthUs: 235000000
            // The word-timed sources never answer; LRCLIB does.
            fetch: function(url, done) {
                if (url.indexOf("lrclib.net/api/get") >= 0)
                    done(null, { syncedLyrics: "[00:06.94]Spent 24 hours" })
            }
        }
    }

    // Answers only when the test says so.
    property var pending: []
    Component {
        id: heldComp
        LyricsSource {
            enabled: true
            delayMs: 10
            artist: "Maroon 5"
            title: "Girls Like You"
            lengthUs: 235000000
            fetch: function(url, done) { tc.pending.push({ url: url, done: done }) }
        }
    }

    function test_hovering_while_loading_asks_once() {
        pending = []
        const l = createTemporaryObject(heldComp, tc)
        l.wanted = true
        tryVerify(() => pending.length === 2)
        l.wanted = false
        l.wanted = true
        compare(l.state, "loading")
        wait(50)
        compare(pending.length, 2)
        pending[0].done(null, { ttml: ttml })
        pending[1].done(null, null)
        tryCompare(l, "state", "synced")
        compare(l.lines[0].words.length, 3)
    }

    function test_coming_back_to_a_song_waits_for_its_new_request() {
        pending = []
        const l = createTemporaryObject(heldComp, tc)
        l.wanted = true
        tryVerify(() => pending.length === 2)
        l.title = "Other"
        tryVerify(() => pending.length === 4)
        l.title = "Girls Like You"
        tryVerify(() => pending.length === 6)
        // The first request is out of date: one early miss must not settle anything.
        pending[0].done(null, null)
        compare(pending.length, 6)
        compare(l.state, "loading")
    }

    function test_a_result_missing_a_source_is_asked_again_next_time() {
        answers = { "/getLyrics": ["HTTP 500", null], "/api/get": [null, { syncedLyrics: "[00:06.94]Spent 24 hours" }] }
        const l = make()
        l.wanted = true
        tryCompare(l, "state", "synced")
        const sent = requests.length
        // The same song keeps showing it without asking again.
        l.wanted = false
        l.wanted = true
        compare(l.state, "synced")
        wait(50)
        compare(requests.length, sent)
        l.title = "Other"
        l.title = "Girls Like You"
        tryVerify(() => requests.length > sent)
    }

    function test_nothing_found_while_offline_is_not_remembered() {
        answers = { "/getLyrics": ["HTTP 0", null], "lrc.red": ["HTTP 0", null] }
        const l = make()
        l.off = ["lrclib"]
        l.wanted = true
        tryCompare(l, "state", "none")
        answers = { "/getLyrics": [null, { ttml: ttml }] }
        l.wanted = false
        l.wanted = true
        tryCompare(l, "state", "synced")
    }

    function test_off() {
        const l = make()
        l.enabled = false
        l.wanted = true
        compare(l.state, "off")
        wait(50)
        compare(requests.length, 0)
    }
}
