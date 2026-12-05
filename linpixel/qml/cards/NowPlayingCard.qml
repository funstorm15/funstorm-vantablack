import QtQuick
import QtQuick.Layouts
import Linpixel
import "../components"
import ".."

// Big artwork, bold title, a thin progress line and one row of controls.
Card {
    id: card

    Placeholder {
        anchors.centerIn: parent
        visible: !Media.hasPlayer
        icon: "view-media-track"
        title: "Nothing playing"
    }

    RowLayout {
        anchors.fill: parent
        visible: Media.hasPlayer
        spacing: 14 * Theme.s
        RoundedImage {
            Layout.preferredWidth: card.contentItem.height
            Layout.preferredHeight: card.contentItem.height
            radius: 12 * Theme.s
            source: Media.artUrl
            fallbackIcon: Media.playerIcon
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Notch.tab = "media" }
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 1 * Theme.s
            Text { Layout.fillWidth: true; text: Media.title; elide: Text.ElideRight; color: Theme.text; font.pixelSize: Theme.fontTitle + 3; font.weight: Font.Bold }
            Text { Layout.fillWidth: true; text: Media.artist || Media.playerName; elide: Text.ElideRight; color: Theme.dim; font.pixelSize: Theme.fontBody }
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                SpectrumView {
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                    height: Math.min(parent.height, 26 * Theme.s)
                    running: Media.playing && Notch.expanded && Notch.tab === "home"
                }
            }
            SlimSlider {
                Layout.fillWidth: true
                visible: Media.length > 0
                interactive: Media.canSeek
                value: Media.length > 0 ? Media.position / Media.length : 0
                onReleased: (v) => Media.seek(Math.round(v * Media.length))
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 2 * Theme.s
                Text { Layout.preferredWidth: 44 * Theme.s; text: Media.length > 0 ? Theme.clock(Media.position) : ""; color: Theme.faint; font.pixelSize: Theme.fontSmall; font.family: Theme.mono; font.features: { "tnum": 1 } }
                Item { Layout.fillWidth: true }
                IconButton { icon: "media-skip-backward"; enabled: Media.canPrevious; onClicked: Media.previous() }
                IconButton { icon: Media.playing ? "media-playback-pause" : "media-playback-start"; filled: true; size: 34 * Theme.s; iconSize: 15 * Theme.s; onClicked: Media.playPause() }
                IconButton { icon: "media-skip-forward"; enabled: Media.canNext; onClicked: Media.next() }
                Item { Layout.fillWidth: true }
                Text { Layout.preferredWidth: 44 * Theme.s; horizontalAlignment: Text.AlignRight; text: Media.length > 0 ? "-" + Theme.clock(Media.length - Media.position) : ""; color: Theme.faint; font.pixelSize: Theme.fontSmall; font.family: Theme.mono; font.features: { "tnum": 1 } }
            }
        }
    }
}
