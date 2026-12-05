import QtQuick
import Linpixel
import ".."

// Synced lyrics that follow playback; click a line to jump there.
ListView {
    id: view
    property real fontSize: 16
    property color activeColor: Theme.text
    property color idleColor: Theme.faint
    property bool centerAlign: false
    model: Media.lyrics
    clip: true
    spacing: fontSize * 0.55
    boundsBehavior: Flickable.StopAtBounds
    highlightRangeMode: Media.lyricsState === "synced" ? ListView.ApplyRange : ListView.NoHighlightRange
    preferredHighlightBegin: height * 0.35
    preferredHighlightEnd: height * 0.45
    highlightMoveDuration: Theme.dur(350)
    currentIndex: Media.lyricIndex
    interactive: true
    header: Item { height: view.height * 0.3 }
    footer: Item { height: view.height * 0.5 }
    delegate: Text {
        required property var modelData
        required property int index
        width: view.width
        text: modelData.text === "" ? "♪" : modelData.text
        wrapMode: Text.WordWrap
        horizontalAlignment: view.centerAlign ? Text.AlignHCenter : Text.AlignLeft
        font.pixelSize: view.fontSize
        font.weight: index === Media.lyricIndex ? Font.Bold : Font.DemiBold
        color: Media.lyricsState !== "synced" ? Theme.dim : index === Media.lyricIndex ? view.activeColor : view.idleColor
        opacity: Media.lyricsState !== "synced" || index === Media.lyricIndex ? 1 : Math.max(0.35, 1 - Math.abs(index - Media.lyricIndex) * 0.12)
        Behavior on color { ColorAnimation { duration: Theme.dur(200) } }
        MouseArea {
            anchors.fill: parent
            enabled: Media.lyricsState === "synced" && Media.canSeek
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: Media.seek(modelData.time)
        }
    }
}
