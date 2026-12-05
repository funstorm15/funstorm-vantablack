import QtQuick
import QtQuick.Layouts
import Linpixel
import "../components"
import ".."

Item {
    id: tab
    Placeholder {
        anchors.centerIn: parent
        visible: !Media.hasPlayer
        icon: "view-media-track"
        title: "Nothing playing"
        message: "Anything that shows up in Plasma's media controls (Spotify, Firefox, Chromium, VLC, mpv…) appears here."
    }

    RowLayout {
        anchors.fill: parent
        visible: Media.hasPlayer
        spacing: Theme.gap * 2

        // Left: artwork, track, controls
        ColumnLayout {
            Layout.preferredWidth: 270 * Theme.s
            Layout.maximumWidth: 270 * Theme.s
            Layout.minimumWidth: 270 * Theme.s
            Layout.fillHeight: true
            spacing: 6 * Theme.s
            // The cover takes the height left after the text and controls; the live equalizer
            // plays behind it, bass at the outer ends so the strongest bars show on both sides.
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 60 * Theme.s
                SpectrumView {
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                    height: cover.height * 0.92
                    style: "bars"
                    reversed: true
                    opacity: 0.9
                    running: Media.playing && Notch.expanded && Notch.tab === "media"
                }
                RoundedImage {
                    id: cover
                    anchors.centerIn: parent
                    width: Math.min(parent.height, 176 * Theme.s)
                    height: width
                    radius: Math.max(8 * Theme.s, width * 0.09)
                    source: Media.artUrl
                    fallbackIcon: Media.playerIcon
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Media.raise() }
                }
            }
            Text { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; text: Media.title; elide: Text.ElideRight; color: Theme.text; font.pixelSize: Theme.fontTitle + 1; font.weight: Font.DemiBold }
            Text { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; text: [Media.artist, Media.album].filter(x => x).join(" · "); elide: Text.ElideRight; color: Theme.dim; font.pixelSize: Theme.fontBody }
            SlimSlider {
                Layout.fillWidth: true
                visible: Media.length > 0
                interactive: Media.canSeek
                value: Media.length > 0 ? Media.position / Media.length : 0
                onReleased: (v) => Media.seek(Math.round(v * Media.length))
            }
            RowLayout {
                Layout.fillWidth: true
                visible: Media.length > 0
                Text { text: Theme.clock(Media.position); color: Theme.faint; font.pixelSize: Theme.fontSmall; font.family: Theme.mono; font.features: { "tnum": 1 } }
                Item { Layout.fillWidth: true }
                Text { text: "-" + Theme.clock(Media.length - Media.position); color: Theme.faint; font.pixelSize: Theme.fontSmall; font.family: Theme.mono; font.features: { "tnum": 1 } }
            }
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 8 * Theme.s
                IconButton { icon: "media-playlist-shuffle"; tip: "Shuffle"; checked: Media.shuffle; onClicked: Media.toggleShuffle() }
                IconButton { icon: "media-skip-backward"; enabled: Media.canPrevious; size: 36 * Theme.s; iconSize: 18 * Theme.s; onClicked: Media.previous() }
                IconButton { icon: Media.playing ? "media-playback-pause" : "media-playback-start"; filled: true; size: 44 * Theme.s; iconSize: 20 * Theme.s; onClicked: Media.playPause() }
                IconButton { icon: "media-skip-forward"; enabled: Media.canNext; size: 36 * Theme.s; iconSize: 18 * Theme.s; onClicked: Media.next() }
                IconButton { icon: Media.loop === "Track" ? "media-repeat-single" : "media-playlist-repeat"; tip: "Repeat: " + Media.loop; checked: Media.loop !== "None"; onClicked: Media.cycleLoop() }
            }
            // Player switcher when several are open
            Flow {
                Layout.fillWidth: true
                Layout.topMargin: 2 * Theme.s
                visible: Media.players.length > 1
                spacing: 4 * Theme.s
                Repeater {
                    model: Media.players
                    Chip {
                        text: modelData.name
                        icon: modelData.playing ? "media-playback-start" : ""
                        checked: modelData.service === Media.currentService
                        onClicked: Media.selectPlayer(modelData.service)
                    }
                }
            }
        }

        // Right: lyrics
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Theme.radiusCard
            color: Theme.card
            clip: true

            Placeholder {
                anchors.centerIn: parent
                visible: Media.lyricsState !== "synced" && Media.lyricsState !== "plain"
                icon: "view-media-lyrics"
                title: Media.lyricsState === "loading" ? "Finding lyrics…" : "No lyrics"
                message: Media.lyricsState === "missing" ? "LRCLIB has no lyrics for this track." : Media.lyricsState === "none" ? "Lyrics are off in Settings, Media." : ""
                actionText: Media.lyricsState === "missing" ? "Try again" : ""
                onAction: Media.retryLyrics()
            }
            LyricsView {
                anchors.fill: parent
                anchors.margins: Theme.pad
                visible: Media.lyricsState === "synced" || Media.lyricsState === "plain"
                fontSize: Theme.fontTitle + 1
                activeColor: Theme.accent
            }
            IconButton {
                anchors { right: parent.right; top: parent.top; margins: 6 * Theme.s }
                visible: Media.lyricsState === "synced" || Media.lyricsState === "plain"
                icon: "view-fullscreen"; tip: "Fullscreen lyrics"
                onClicked: Notch.lyricsRequested()
            }
        }
    }
}
