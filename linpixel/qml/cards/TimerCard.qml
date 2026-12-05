import QtQuick
import QtQuick.Layouts
import Linpixel
import "../components"
import ".."

// Focus timer: the time, a thin progress bar, then presets (idle) or controls (running).
Card {
    id: card
    readonly property real frac: Notch.timerActive && Notch.timerTotal > 0 ? Notch.timerNow / Notch.timerTotal : 0

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        Item { Layout.fillHeight: true }
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: Notch.timerActive ? Notch.timerText(Notch.timerNow) : Config.timerMinutes + ":00"
            color: Notch.timerActive && !Notch.timerRunning ? Theme.dim : Theme.text
            font.pixelSize: Theme.fontBig - 2
            font.weight: Font.Bold
            font.family: Theme.mono; font.features: { "tnum": 1 }
        }
        Item { Layout.preferredHeight: 6 * Theme.s }
        // Progress: an empty track while idle keeps the layout still.
        Rectangle {
            Layout.fillWidth: true
            Layout.leftMargin: 6 * Theme.s; Layout.rightMargin: 6 * Theme.s
            implicitHeight: 4 * Theme.s
            radius: height / 2
            color: Theme.alpha(Theme.text, 0.12)
            Rectangle {
                width: parent.width * card.frac
                height: parent.height
                radius: height / 2
                color: Theme.accent
                visible: card.frac > 0
                Behavior on width { enabled: Theme.motion; NumberAnimation { duration: 900 } }
            }
        }
        Item { Layout.fillHeight: true }

        // Presets: one segmented row that always fits the card.
        Rectangle {
            Layout.fillWidth: true
            visible: !Notch.timerActive
            implicitHeight: 26 * Theme.s
            radius: height / 2
            color: Theme.alpha(Theme.text, 0.07)
            RowLayout {
                anchors { fill: parent; margins: 2 * Theme.s }
                spacing: 2 * Theme.s
                Repeater {
                    model: [5, 15, 25, 50]
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        readonly property bool sel: Config.timerMinutes === modelData
                        radius: height / 2
                        color: sel ? Theme.accent : segMouse.containsMouse ? Theme.alpha(Theme.text, 0.1) : "transparent"
                        Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
                        Text {
                            anchors.centerIn: parent
                            text: modelData + "m"
                            color: parent.sel ? Theme.onAccent : Theme.dim
                            font.pixelSize: Theme.fontSmall
                            font.weight: parent.sel ? Font.DemiBold : Font.Medium
                        }
                        MouseArea { id: segMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Notch.startTimer(modelData) }
                        Accessible.role: Accessible.Button
                        Accessible.name: "Start a " + modelData + " minute timer"
                    }
                }
            }
        }
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            visible: Notch.timerActive
            spacing: 6 * Theme.s
            IconButton { icon: Notch.timerRunning ? "media-playback-pause" : "media-playback-start"; filled: true; size: 26 * Theme.s; iconSize: 13 * Theme.s; tip: Notch.timerRunning ? "Pause" : "Resume"; onClicked: Notch.timerRunning ? Notch.pauseTimer() : Notch.resumeTimer() }
            Chip { text: "+1m"; onClicked: Notch.addMinute() }
            IconButton { icon: "media-playback-stop"; size: 26 * Theme.s; iconSize: 13 * Theme.s; tip: "Stop"; onClicked: Notch.stopTimer() }
        }
    }
}
