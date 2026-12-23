import QtQuick
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import "logic.js" as L

Item {
    id: music

    property var player: null
    // The island's song clock (LivePosition), shared: this tab is made again on every open, and a
    // clock of its own would start from Plasma's stale copy of the position.
    property LivePosition clock: null
    // Other players to switch to; chips show when there's more than one.
    property var choices: []
    signal picked(var p)
    property string artUrl: ""
    property color tint: palette.brightText
    property bool coverHidden: false
    // LyricsSource; the lyrics button only shows when it's on.
    property var lyrics: null
    // From Settings. The button asks for a change, which comes back through here.
    property bool showLyrics: true
    signal lyricsPicked(bool on)
    readonly property bool lyricsOn: lyrics !== null && lyrics.enabled
    readonly property bool wantsLyrics: showLyrics && visible
    onWantsLyricsChanged: if (lyrics) lyrics.wanted = wantsLyrics
    onLyricsChanged: if (lyrics) lyrics.wanted = wantsLyrics
    property bool leaving: false
    Component.onDestruction: {
        leaving = true
        if (lyrics)
            lyrics.wanted = false
    }
    // The panel closing on another screen says it's done with them; this one isn't.
    Connections {
        target: music.lyrics
        function onWantedChanged() { if (!music.leaving && !music.lyrics.wanted && music.wantsLyrics) music.lyrics.wanted = true }
    }
    // There are lyrics to show: the player moves to the left and they take the right.
    readonly property bool split: player !== null && showLyrics && lyricsOn && (lyrics.state === "synced" || lyrics.state === "plain")
    // From the big player (0) to the small one with the lyrics beside it (1). First the player makes
    // room on the left, then the lyrics open towards the right; back again it runs the other way round.
    property real spread: split ? 1 : 0
    property bool ready: false
    Component.onCompleted: ready = true
    Behavior on spread {
        enabled: music.ready && music.visible
        NumberAnimation { duration: 560 }
    }
    readonly property bool moving: spread > 0 && spread < 1
    readonly property real slide: eased(spread / 0.7)
    readonly property real reveal: eased((spread - 0.35) / 0.65)
    function eased(t) {
        t = Math.max(0, Math.min(1, t))
        return t < 0.5 ? 4 * t * t * t : 1 - Math.pow(2 - 2 * t, 3) / 2
    }
    function between(big, small) { return big + (small - big) * slide }

    // Apps playing sound (SoundSource.apps). The player's own streams are what the slider changes, as
    // on the Sound Mixer: many players, all browsers among them, ignore the volume set through MPRIS.
    property var soundApps: []
    readonly property var streams: L.playerStreams(player, soundApps)
    readonly property real fullVolume: 65536
    readonly property real volume: streams.length ? (streams.every(s => s.muted) ? 0 : Math.min(1, Math.max(...streams.map(s => s.volume)) / fullVolume))
                                                  : player ? player.volume || 0 : 0
    // A browser's stream is gone a while after a pause; then there's nothing to change.
    readonly property bool canSetVolume: streams.length > 0 || (player !== null && !L.ignoresVolume(player))
    function setVolume(v) {
        if (!streams.length) {
            player.volume = v
            return
        }
        const to = Math.round(v * fullVolume)
        for (const s of streams) {
            // Down to 0 mutes and up again unmutes, as on the Sound Mixer.
            const muted = L.mutedAfter(to, s.muted, to > s.volume)
            s.volume = to
            if (muted !== s.muted)
                s.muted = muted
        }
    }

    property color accentTint: palette.accent
    readonly property bool playing: player !== null && player.playbackStatus === L.Status.Playing
    readonly property string appIcon: player ? player.iconName || player.desktopEntry || "" : ""
    readonly property color dim: Qt.rgba(palette.windowText.r, palette.windowText.g, palette.windowText.b, 0.62)

    implicitHeight: 330

    Text {
        visible: music.player === null
        anchors.centerIn: parent
        text: "Nothing playing"
        color: palette.placeholderText
        font.pixelSize: 13
    }

    // How far the glow reaches past this tab: to the island's sides and bottom, and up to the tabs.
    property real glowSide: 0
    property real glowTop: 0
    property real glowBottom: 0
    // The island's bottom corners.
    property real glowRadius: 0

    // The cover, blurred, over everything below the tabs, so each song tints the panel. Nothing is
    // painted in the island's own colour: on a see-through island that showed as a dark box.
    Item {
        objectName: "musicGlow"
        anchors.fill: parent
        anchors.leftMargin: -music.glowSide
        anchors.rightMargin: -music.glowSide
        anchors.topMargin: -music.glowTop
        anchors.bottomMargin: -music.glowBottom
        visible: music.player !== null && glowSource.status === Image.Ready

        Image {
            id: glowSource
            anchors.fill: parent
            source: music.player ? music.artUrl : ""
            // A few pixels, smoothly stretched, is already a soft colour field; the blur only hides the seams.
            sourceSize: Qt.size(6, 6)
            smooth: true
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: false
        }
        // Where it shows: round at the island's corners, fading in below the tabs.
        Rectangle {
            id: glowMask
            anchors.fill: parent
            bottomLeftRadius: music.glowRadius
            bottomRightRadius: music.glowRadius
            gradient: Gradient {
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 0.16; color: "black" }
            }
            layer.enabled: true
            visible: false
        }
        MultiEffect {
            anchors.fill: parent
            source: glowSource
            autoPaddingEnabled: false
            blurEnabled: true
            blur: 1
            blurMax: 64
            saturation: 0.2
            opacity: 0.4
            maskEnabled: true
            maskSource: glowMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }
    }

    LyricsView {
        id: lyricsView
        objectName: "lyricsView"
        visible: music.player !== null && music.spread > 0
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        x: deck.x + deck.width + 28
        width: parent.width - 340 - 28
        openWidth: width * music.reveal
        state: music.lyrics ? music.lyrics.state : "off"
        lines: music.lyrics ? music.lyrics.lines : []
        plain: music.lyrics ? music.lyrics.plain : ""
        positionMs: music.clock ? music.clock.value / 1000 : 0
        playing: music.playing
        onSeekRequested: ms => {
            if (music.player && music.player.canSeek !== false) {
                music.player.position = Math.round(ms * 1000)
                // Not every player announces a seek, so the clock is moved here too.
                if (music.clock)
                    music.clock.moveTo(ms * 1000)
            }
        }
    }

    Column {
        id: deck
        readonly property real fullWidth: Math.min(720, parent.width - 80)
        width: music.between(fullWidth, 340)
        x: music.between((parent.width - fullWidth) / 2, 0)
        anchors.verticalCenter: parent.verticalCenter
        visible: music.player !== null
        spacing: 0

        Row {
            width: parent.width
            spacing: music.between(30, 18)

            Item {
                id: coverBox
                width: music.between(170, 116)
                height: width
                RectangularShadow {
                    anchors.fill: parent
                    offset.y: 14
                    blur: 40
                    radius: 16
                    color: Qt.rgba(0, 0, 0, 0.6)
                }
                CoverArt {
                    objectName: "musicCover"
                    opacity: music.coverHidden ? 0 : 1
                    // On the way it's only scaled, so its rounded picture isn't made again for every frame.
                    width: music.moving ? 170 : parent.width
                    height: width
                    scale: parent.width / width
                    transformOrigin: Item.TopLeft
                    radius: 16 / scale
                    source: music.player ? music.artUrl : ""
                    fallbackIcon: music.appIcon
                }
            }

            Column {
                width: parent.width - coverBox.width - parent.spacing
                anchors.verticalCenter: parent.verticalCenter

                Item {
                    width: parent.width
                    height: title.implicitHeight * title.scale
                    Text {
                        id: title
                        objectName: "title"
                        width: parent.width / scale
                        text: music.player ? L.displayTitle(music.player.track) : ""
                        color: palette.windowText
                        // Scaled on the way: the font itself only comes in whole sizes, which would jerk.
                        font.pixelSize: music.spread === 1 ? 18 : 26
                        scale: music.moving ? music.between(26, 18) / 26 : 1
                        transformOrigin: Item.TopLeft
                        font.weight: Font.Bold
                        elide: Text.ElideRight
                    }
                }
                Text {
                    width: parent.width
                    topPadding: 6
                    text: music.player ? [music.player.artist, music.player.album].filter(s => s).join(" · ") : ""
                    color: music.dim
                    font.pixelSize: 14
                    elide: Text.ElideRight
                }
                // With more than one player open, pick which one the island follows.
                Flow {
                    objectName: "playerChips"
                    width: parent.width
                    visible: music.choices.length > 1
                    topPadding: 8
                    spacing: 6
                    // The chips hold plain text, never the player objects: a player that quits (Spotifry
                    // restarting) while the tab builds its chips would leave the list pointing at a dead object.
                    Repeater {
                        model: music.choices.length > 1 ? music.choices.map(p => ({ name: p.objectName || "", label: p.identity || p.objectName || "Player" })) : []
                        delegate: Rectangle {
                            required property var modelData
                            required property int index
                            readonly property bool current: music.player !== null
                                && (music.choices[index] === music.player || modelData.name !== "" && modelData.name === (music.player.objectName || ""))
                            objectName: "playerChip" + index
                            width: chipLabel.implicitWidth + 22
                            height: 24
                            radius: 12
                            color: current ? palette.windowText : chipArea.containsMouse ? palette.button : palette.alternateBase
                            Text {
                                id: chipLabel
                                anchors.centerIn: parent
                                text: modelData.label
                                color: parent.current ? palette.window : palette.windowText
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                            }
                            MouseArea {
                                id: chipArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    const p = music.choices[parent.index]
                                    if (p)
                                        music.picked(p)
                                }
                            }
                        }
                    }
                }
                // The volume goes here, or below the cover when the player is narrow.
                Item {
                    id: besideCover
                    visible: music.slide < 1
                    width: parent.width
                    height: (34 + 28) * (1 - music.slide)
                }
            }
        }
        Item {
            id: belowCover
            visible: music.slide > 0
            width: parent.width
            height: (34 + 16) * music.slide
        }

        Item { width: 1; height: music.between(26, 16) }

        VolumeSlider {
            objectName: "progress"
            width: parent.width
            fill: music.tint
            trackColor: Qt.rgba(palette.windowText.r, palette.windowText.g, palette.windowText.b, 0.14)
            enabled: music.player !== null && music.player.canSeek
            dimmed: !enabled
            value: music.player && music.player.length > 0 ? (music.clock ? music.clock.value : 0) / music.player.length : 0
            onMoved: v => {
                music.player.position = Math.round(v * music.player.length)
                if (music.clock)
                    music.clock.moveTo(v * music.player.length)
            }
        }
        Item {
            width: parent.width
            height: 16
            Text {
                text: music.player ? L.formatTime(music.clock ? music.clock.value : 0) : ""
                color: music.dim
                font.pixelSize: 11
            }
            Text {
                anchors.right: parent.right
                text: music.player ? L.formatTime(music.player.length) : ""
                color: music.dim
                font.pixelSize: 11
            }
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            topPadding: 8
            spacing: music.between(22, 12)
            ControlButton {
                objectName: "shuffle"
                anchors.verticalCenter: parent.verticalCenter
                visible: music.player !== null && (music.player.shuffle ?? 0) !== L.Shuffle.Unknown
                iconName: "media-playlist-shuffle"
                iconColor: music.player && music.player.shuffle === L.Shuffle.On ? music.accentTint : palette.mid
                onClicked: music.player.shuffle = music.player.shuffle === L.Shuffle.On ? L.Shuffle.Off : L.Shuffle.On
            }
            ControlButton {
                objectName: "prev"
                anchors.verticalCenter: parent.verticalCenter
                iconName: "media-skip-backward"
                enabled: music.player !== null && music.player.canGoPrevious
                onClicked: music.player.Previous()
            }
            Rectangle {
                objectName: "playPause"
                anchors.verticalCenter: parent.verticalCenter
                width: 54
                height: 54
                radius: 27
                color: playArea.pressed ? palette.text : palette.windowText
                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: 24
                    height: 24
                    source: music.playing ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"
                    color: palette.window
                    isMask: true
                }
                MouseArea {
                    id: playArea
                    anchors.fill: parent
                    onClicked: music.player.PlayPause()
                }
            }
            ControlButton {
                objectName: "next"
                anchors.verticalCenter: parent.verticalCenter
                iconName: "media-skip-forward"
                enabled: music.player !== null && music.player.canGoNext
                onClicked: music.player.Next()
            }
            ControlButton {
                objectName: "loop"
                anchors.verticalCenter: parent.verticalCenter
                visible: music.player !== null && (music.player.loopStatus ?? 0) !== L.Loop.Unknown
                iconName: music.player && music.player.loopStatus === L.Loop.Track ? "media-repeat-single" : "media-playlist-repeat"
                iconColor: music.player && music.player.loopStatus > L.Loop.None ? music.accentTint : palette.mid
                onClicked: music.player.loopStatus = L.nextLoop(music.player.loopStatus)
            }
            ControlButton {
                objectName: "lyricsToggle"
                anchors.verticalCenter: parent.verticalCenter
                visible: music.lyricsOn
                iconName: "view-media-lyrics"
                iconColor: music.showLyrics ? music.accentTint : palette.mid
                onClicked: music.lyricsPicked(!music.showLyrics)
            }
        }
    }

    Item {
        // It changes places halfway, while it's faded out.
        parent: music.slide >= 0.5 ? belowCover : besideCover
        opacity: Math.max(0, Math.abs(2 * music.slide - 1) * 1.6 - 0.6)
        anchors.fill: parent

        Row {
            anchors.bottom: parent.bottom
            height: 34
            spacing: 10
            Kirigami.Icon {
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16
                source: "audio-volume-high"
                color: music.dim
                isMask: true
            }
            VolumeSlider {
                anchors.verticalCenter: parent.verticalCenter
                width: 130
                fill: music.tint
                trackColor: Qt.rgba(palette.windowText.r, palette.windowText.g, palette.windowText.b, 0.14)
                objectName: "playerVolume"
                enabled: music.canSetVolume
                dimmed: !enabled
                value: music.volume
                onMoved: v => music.setVolume(v)
            }
        }

        Rectangle {
            visible: music.player !== null && music.player.canRaise
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            width: openRow.implicitWidth + 28
            height: 34
            radius: height / 2
            color: openArea.containsMouse ? Qt.rgba(palette.windowText.r, palette.windowText.g, palette.windowText.b, 0.14) : Qt.rgba(palette.window.r, palette.window.g, palette.window.b, 0.5)
            border.color: Qt.rgba(palette.windowText.r, palette.windowText.g, palette.windowText.b, 0.12)
            Row {
                id: openRow
                anchors.centerIn: parent
                spacing: 8
                Kirigami.Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 13
                    height: 13
                    source: "external-link-symbolic"
                    color: palette.windowText
                    isMask: true
                }
                Text {
                    text: "Open " + (music.player ? music.player.identity : "")
                    color: palette.windowText
                    font.pixelSize: 12
                }
            }
            MouseArea {
                id: openArea
                anchors.fill: parent
                hoverEnabled: true
                onClicked: music.player.Raise()
            }
        }
    }

    // Lyrics are on but there are none to show: a word about it below the buttons.
    Text {
        objectName: "lyricsStatus"
        visible: music.player !== null && music.showLyrics && music.lyricsOn && music.spread === 0 && text !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        text: !music.lyrics ? "" : music.lyrics.state === "loading" ? "Looking for lyrics…"
            : music.lyrics.state === "instrumental" ? "Instrumental"
            : music.lyrics.state === "none" ? "No lyrics found for this song" : ""
        color: music.dim
        font.pixelSize: 12
    }
}
