import QtQuick
import QtQuick.Window
import Linpixel
import "components"

// Fullscreen synced lyrics over an album-color backdrop. Esc or a click on × closes it.
Window {
    id: w
    visible: true
    visibility: Window.FullScreen
    title: "linPixel lyrics"
    color: "#0b0b0e"

    readonly property color base: Media.artColor
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.darker(w.base, 1.6) }
            GradientStop { position: 1.0; color: "#08080a" }
        }
    }
    Image {
        anchors.fill: parent
        source: Media.artUrl
        fillMode: Image.PreserveAspectCrop
        opacity: 0.12
        sourceSize.width: 64
        smooth: true
    }

    Row {
        id: head
        anchors { left: parent.left; top: parent.top; margins: 48 }
        spacing: 18
        RoundedImage { width: 84; height: 84; radius: 14; source: Media.artUrl; fallbackIcon: Media.playerIcon }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            Text { text: Media.title; color: "white"; font.pixelSize: 26; font.weight: Font.Bold }
            Text { text: Media.artist; color: "#c8ffffff"; font.pixelSize: 18 }
        }
    }

    LyricsView {
        anchors { top: head.bottom; bottom: controls.top; horizontalCenter: parent.horizontalCenter; topMargin: 24; bottomMargin: 24 }
        width: Math.min(parent.width - 120, 1100)
        fontSize: Math.max(28, Math.min(54, w.height / 18))
        activeColor: "white"
        idleColor: "#80ffffff"
        centerAlign: true
        visible: Media.lyricsState === "synced" || Media.lyricsState === "plain"
    }
    Text {
        anchors.centerIn: parent
        visible: !(Media.lyricsState === "synced" || Media.lyricsState === "plain")
        text: !Media.hasPlayer ? "Nothing playing" : Media.lyricsState === "loading" ? "Finding lyrics…" : "No lyrics for this track"
        color: "#b0ffffff"
        font.pixelSize: 28
    }

    Row {
        id: controls
        anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter; bottomMargin: 40 }
        spacing: 18
        opacity: hover.hovered ? 1 : 0.35
        Behavior on opacity { NumberAnimation { duration: 200 } }
        IconButton { icon: "media-skip-backward"; color: "white"; size: 48; iconSize: 22; onClicked: Media.previous() }
        IconButton { icon: Media.playing ? "media-playback-pause" : "media-playback-start"; filled: true; size: 60; iconSize: 26; onClicked: Media.playPause() }
        IconButton { icon: "media-skip-forward"; color: "white"; size: 48; iconSize: 22; onClicked: Media.next() }
        HoverHandler { id: hover }
    }
    IconButton { anchors { right: parent.right; top: parent.top; margins: 28 }; icon: "window-close"; color: "white"; size: 40; iconSize: 18; tip: "Close (Esc)"; onClicked: w.close() }
    Shortcut { sequences: ["Escape", "F11", "Q"]; onActivated: w.close() }
    Shortcut { sequence: "Space"; onActivated: Media.playPause() }
    Shortcut { sequence: "Right"; onActivated: Media.next() }
    Shortcut { sequence: "Left"; onActivated: Media.previous() }
}
