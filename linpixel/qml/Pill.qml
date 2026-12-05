import QtQuick
import Linpixel
import "components"

// The collapsed notch: integrated clock + live system status (Wi-Fi, Bluetooth, Battery, DND, Media).
Item {
    id: root
    readonly property real padX: Math.round(13 * Theme.s)
    readonly property bool showLyric: Config.showLyricsInPill && Media.playing && Media.lyricLine !== ""
    readonly property bool statusMode: Config.pillContent === "status"
    // Idle: nothing playing and no urgent status to expand for, so the clock & compact indicators sit centered.
    readonly property bool idle: (Config.pillContent === "clock" || statusMode) && !Media.playing && !Stats.anyCritical
                                 && Agents.waiting === 0 && Agents.working === 0 && !Notch.timerActive
    implicitWidth: idle ? (statusMode ? idleRow.implicitWidth + Math.round(32 * Theme.s)
                                      : bigClock.implicitWidth + Math.round(56 * Theme.s))
                        : left.width + right.width + padX * 2 + (root.showWave ? root.waveW + 2 * root.waveGap
                                                                  : left.width > 0 && right.width > 0 ? Math.round(24 * Theme.s) : 0)
    // Playing: a line of light from the artwork to the Wi-Fi icon, riding the music.
    readonly property bool showWave: Config.showVisualizer && Media.playing && !idle
    readonly property real waveW: Math.round(96 * Theme.s)
    readonly property real waveGap: Math.round(8 * Theme.s)

    readonly property string timeFormat: Qt.locale().timeFormat(Locale.ShortFormat).toLowerCase().indexOf("ap") >= 0 ? "h:mm" : "HH:mm"
    property string time: Qt.formatTime(new Date(), timeFormat)
    Timer {
        // Wake once a minute, on the minute.
        interval: 60000 - (Date.now() % 60000) + 50
        running: true
        repeat: true
        onTriggered: {
            var now = new Date()
            root.time = Qt.formatTime(now, root.timeFormat)
            interval = 60000 - (Date.now() % 60000) + 50
        }
    }

    function wifiGlyph() {
        if (Controls.wiredName !== "" && (!Controls.wifiEnabled || Controls.wifiSsid === ""))
            return "network-wired"
        if (!Controls.wifiEnabled || Controls.wifiSsid === "")
            return "network-wireless-disconnected"
        var sig = Controls.wifiSignal
        return sig >= 75 ? "network-wireless-signal-excellent"
             : sig >= 50 ? "network-wireless-signal-good"
             : sig >= 25 ? "network-wireless-signal-ok"
             : "network-wireless-signal-weak"
    }

    function batteryGlyph() {
        if (Stats.charging)
            return "battery-full-charging"
        return Stats.battery >= 75 ? "battery-full"
             : Stats.battery >= 40 ? "battery-good"
             : Stats.battery > 15 ? "battery-low"
             : "battery-caution"
    }

    // Idle mode 1: clock only
    Text {
        id: bigClock
        anchors.centerIn: parent
        visible: root.idle && !root.statusMode
        text: root.time
        color: Theme.text
        font.pixelSize: Math.round(15 * Theme.s)
        font.weight: Font.Bold
        font.family: Theme.mono; font.features: { "tnum": 1 }
    }

    // Idle mode 2: integrated glass status notch (Wi-Fi/BT/DND · Clock · Battery)
    Row {
        id: idleRow
        anchors.centerIn: parent
        visible: root.idle && root.statusMode
        spacing: Math.round(8 * Theme.s)

        Row {
            spacing: Math.round(5 * Theme.s)
            anchors.verticalCenter: parent.verticalCenter
            IconGlyph {
                name: root.wifiGlyph()
                size: Math.round(13 * Theme.s)
                color: (!Controls.wifiEnabled && Controls.wiredName === "") || (Controls.wifiAvailable && Controls.wifiSsid === "" && Controls.wiredName === "")
                       ? Theme.danger : Theme.dim
                anchors.verticalCenter: parent.verticalCenter
            }
            IconGlyph {
                visible: Controls.btConnectedCount > 0
                name: "network-bluetooth-symbolic"
                size: Math.round(12 * Theme.s)
                color: Theme.accent
                anchors.verticalCenter: parent.verticalCenter
            }
            IconGlyph {
                visible: Controls.doNotDisturb
                name: "notifications-disabled"
                size: Math.round(12 * Theme.s)
                color: Theme.warning
                anchors.verticalCenter: parent.verticalCenter
            }
            IconGlyph {
                visible: Volume.muted
                name: "audio-volume-muted"
                size: Math.round(12 * Theme.s)
                color: Theme.faint
                anchors.verticalCenter: parent.verticalCenter
            }
            // Burn-It session running: a small flame, so a live sandbox is never forgotten
            IconGlyph {
                visible: BurnIt.active
                name: "qrc:/assets/icons/flame.svg"
                size: Math.round(12 * Theme.s)
                color: "#ff8a3d"
                anchors.verticalCenter: parent.verticalCenter
                SequentialAnimation on opacity {
                    running: BurnIt.active && Theme.motion
                    loops: Animation.Infinite
                    NumberAnimation { from: 1; to: 0.55; duration: 1400; easing.type: Easing.InOutSine }
                    NumberAnimation { from: 0.55; to: 1; duration: 1400; easing.type: Easing.InOutSine }
                }
            }
            Rectangle {
                visible: Notifications.unread > 0
                width: Math.round(5 * Theme.s); height: width; radius: width / 2
                color: Theme.accent
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        Rectangle {
            width: 1; height: Math.round(11 * Theme.s)
            color: Theme.alpha(Theme.text, 0.16)
            anchors.verticalCenter: parent.verticalCenter
        }

        // Clock: hours and minutes in Geist SemiBold with tabular figures, a softer colon between.
        Row {
            id: statusClock
            readonly property var parts: root.time.split(":")
            anchors.verticalCenter: parent.verticalCenter
            spacing: Math.round(1 * Theme.s)
            Text {
                text: statusClock.parts[0]
                color: Theme.text
                font.pixelSize: Math.round(14 * Theme.s)
                font.family: Theme.font; font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                text: ":"
                color: Theme.alpha(Theme.text, 0.5)
                font.pixelSize: Math.round(14 * Theme.s)
                font.family: Theme.font; font.weight: Font.DemiBold
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: -Math.round(1 * Theme.s)
            }
            Text {
                text: statusClock.parts.length > 1 ? statusClock.parts[1] : ""
                color: Theme.text
                font.pixelSize: Math.round(14 * Theme.s)
                font.family: Theme.font; font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        Rectangle {
            visible: Stats.battery >= 0
            width: 1; height: Math.round(11 * Theme.s)
            color: Theme.alpha(Theme.text, 0.16)
            anchors.verticalCenter: parent.verticalCenter
        }

        Row {
            visible: Stats.battery >= 0
            spacing: Math.round(3 * Theme.s)
            anchors.verticalCenter: parent.verticalCenter
            IconGlyph {
                name: root.batteryGlyph()
                size: Math.round(13 * Theme.s)
                color: Stats.battery <= 15 && !Stats.charging ? Theme.danger
                     : Stats.charging ? Theme.success : Theme.dim
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                text: Stats.battery + "%"
                color: Stats.battery <= 15 && !Stats.charging ? Theme.danger
                     : Stats.charging ? Theme.success : Theme.dim
                font.pixelSize: Math.round(11.5 * Theme.s)
                font.weight: Font.DemiBold
                font.family: Theme.mono; font.features: { "tnum": 1 }
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    // Active mode (media playing, timer running, agents active, or critical alerts)
    Row {
        id: left
        visible: !root.idle
        anchors { left: parent.left; leftMargin: root.padX; verticalCenter: parent.verticalCenter }
        spacing: Math.round(8 * Theme.s)
        RoundedImage {
            visible: Media.hasPlayer
            width: Math.round(20 * Theme.s); height: width
            radius: 5 * Theme.s
            source: Media.artUrl
            fallbackIcon: Media.playerIcon
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            visible: root.showLyric
            width: Math.min(implicitWidth, 240 * Theme.s)
            text: Media.lyricLine
            elide: Text.ElideRight
            color: Theme.text
            font.pixelSize: Theme.fontSmall + 1
            font.weight: Font.Medium
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    SpectrumView {
        visible: root.showWave
        running: visible && !Notch.expanded
        anchors { left: left.right; right: right.left; leftMargin: root.waveGap; rightMargin: root.waveGap; verticalCenter: parent.verticalCenter }
        height: Math.round(parent.height * 0.78)
    }

    Row {
        id: right
        visible: !root.idle
        anchors { right: parent.right; rightMargin: root.padX; verticalCenter: parent.verticalCenter }
        spacing: Math.round(9 * Theme.s)

        // Critical system state: memory nearly full, CPU pinned. Red, with a slow pulse. (Low battery
        // is shown by the battery item itself turning red; a second "BAT" label only duplicated it.)
        Row {
            visible: Stats.memCritical || Stats.cpuCritical
            spacing: 6 * Theme.s
            anchors.verticalCenter: parent.verticalCenter
            Rectangle {
                width: 7 * Theme.s; height: width; radius: width / 2
                color: Theme.danger
                anchors.verticalCenter: parent.verticalCenter
                SequentialAnimation on opacity {
                    running: (Stats.memCritical || Stats.cpuCritical) && Theme.motion
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.25; duration: 800 }
                    NumberAnimation { to: 1; duration: 800 }
                    onRunningChanged: if (!running) parent.opacity = 1
                }
            }
            Repeater {
                model: [
                    { on: Stats.memCritical, text: "RAM " + Stats.memPercent + "%" },
                    { on: Stats.cpuCritical, text: "CPU " + Stats.cpu + "%" }
                ]
                Text {
                    visible: modelData.on
                    text: modelData.text
                    color: Theme.danger
                    font.pixelSize: Theme.fontSmall + 1
                    font.weight: Font.Bold
                    font.family: Theme.mono; font.features: { "tnum": 1 }
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
        // Agents: amber when one needs you, accent dot while working.
        Row {
            visible: Agents.waiting > 0 || Agents.working > 0
            spacing: 4 * Theme.s
            anchors.verticalCenter: parent.verticalCenter
            Rectangle {
                width: 7 * Theme.s; height: width; radius: width / 2
                color: Agents.waiting > 0 ? Theme.warning : Theme.accent
                anchors.verticalCenter: parent.verticalCenter
                SequentialAnimation on opacity {
                    running: Agents.working > 0 && Agents.waiting === 0 && Theme.motion
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.3; duration: 700 }
                    NumberAnimation { to: 1; duration: 700 }
                    onRunningChanged: if (!running) parent.opacity = 1
                }
            }
            Text {
                text: Agents.waiting > 0 ? Agents.waiting : Agents.working
                color: Agents.waiting > 0 ? Theme.warning : Theme.dim
                font.pixelSize: Theme.fontSmall
                font.weight: Font.DemiBold
                anchors.verticalCenter: parent.verticalCenter
            }
        }
        Row {
            visible: Notch.timerActive
            spacing: 4 * Theme.s
            anchors.verticalCenter: parent.verticalCenter
            IconGlyph { name: "chronometer"; size: 12 * Theme.s; color: Notch.timerRunning ? Theme.accent : Theme.faint; anchors.verticalCenter: parent.verticalCenter }
            Text { text: Notch.timerText(Notch.timerNow); color: Theme.text; font.pixelSize: Theme.fontSmall + 1; font.family: Theme.mono; font.features: { "tnum": 1 }; anchors.verticalCenter: parent.verticalCenter }
        }
        Row {
            visible: Config.pillContent === "stats"
            spacing: 8 * Theme.s
            anchors.verticalCenter: parent.verticalCenter
            Text { text: "CPU " + Stats.cpu + "%"; color: Theme.dim; font.pixelSize: Theme.fontSmall; font.family: Theme.mono; font.features: { "tnum": 1 } }
            Text { text: "RAM " + Stats.memPercent + "%"; color: Theme.dim; font.pixelSize: Theme.fontSmall; font.family: Theme.mono; font.features: { "tnum": 1 } }
            Text { visible: Stats.battery >= 0; text: (Stats.charging ? "⚡" : "") + Stats.battery + "%"; color: Stats.battery <= 15 && !Stats.charging ? Theme.danger : Theme.dim; font.pixelSize: Theme.fontSmall; font.family: Theme.mono; font.features: { "tnum": 1 } }
        }
        IconGlyph {
            visible: root.statusMode
            name: root.wifiGlyph()
            size: Math.round(12 * Theme.s)
            color: Theme.dim
            anchors.verticalCenter: parent.verticalCenter
        }
        Row {
            visible: root.statusMode && Stats.battery >= 0
            spacing: Math.round(2 * Theme.s)
            anchors.verticalCenter: parent.verticalCenter
            IconGlyph {
                name: root.batteryGlyph()
                size: Math.round(12 * Theme.s)
                color: Stats.battery <= 15 && !Stats.charging ? Theme.danger : Stats.charging ? Theme.success : Theme.dim
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                text: Stats.battery + "%"
                color: Stats.battery <= 15 && !Stats.charging ? Theme.danger : Stats.charging ? Theme.success : Theme.dim
                font.pixelSize: Theme.fontSmall
                font.family: Theme.mono; font.features: { "tnum": 1 }
                anchors.verticalCenter: parent.verticalCenter
            }
        }
        Text {
            visible: root.statusMode || Config.pillContent === "clock" || Config.pillContent === "stats"
            text: root.time
            color: Theme.text
            font.pixelSize: Theme.fontSmall + 2
            font.weight: Font.DemiBold
            font.family: Theme.mono; font.features: { "tnum": 1 }
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
