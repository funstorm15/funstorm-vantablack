import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Linpixel
import "../components"
import ".."

// Quick settings: everything you would otherwise open the system tray for.
Item {
    id: root
    property string detail: ""          // "" | wifi | bt | audio
    readonly property bool visibleNow: Notch.expanded && Notch.tab === "controls"
    Binding { target: Controls; property: "active"; value: root.visibleNow }
    onVisibleNowChanged: if (!visibleNow) detail = ""

    readonly property real tileH: Math.round(46 * Theme.s)
    property double now: Date.now()
    Timer { interval: 30000; repeat: true; running: root.visibleNow; onTriggered: root.now = Date.now() }
    onDetailChanged: if (detail === "burn") { BurnIt.refresh(); now = Date.now() }
    function since(ms) {
        var m = Math.max(0, Math.round((now - ms) / 60000))
        return m < 1 ? "just now" : m < 60 ? m + " min" : Math.floor(m / 60) + " h " + (m % 60) + " min"
    }
    function bytes(b) {
        return b < 1024 ? b + " B" : b < 1048576 ? (b / 1024).toFixed(0) + " KB"
             : b < 1073741824 ? (b / 1048576).toFixed(1) + " MB" : (b / 1073741824).toFixed(2) + " GB"
    }

    function wifiIcon(sig) {
        return sig >= 75 ? "network-wireless-signal-excellent" : sig >= 50 ? "network-wireless-signal-good" : sig >= 25 ? "network-wireless-signal-ok" : "network-wireless-signal-weak"
    }

    RowLayout {
        anchors.fill: parent
        spacing: Theme.gap * 1.25

        // ------------------------------------------------ left: toggles or a detail list
        Item {
            Layout.preferredWidth: 272 * Theme.s
            Layout.maximumWidth: 272 * Theme.s
            Layout.fillHeight: true

            ColumnLayout {
                anchors.fill: parent
                visible: root.detail === ""
                spacing: 0
                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    rowSpacing: 6 * Theme.s
                    columnSpacing: 8 * Theme.s

                    Tile {
                        Layout.fillWidth: true; Layout.preferredWidth: 1
                        icon: !Controls.wifiEnabled ? "network-wireless-disconnected" : Controls.wifiSsid ? root.wifiIcon(Controls.wifiSignal) : "network-wireless"
                        title: "Wi-Fi"
                        implicitHeight: root.tileH
                        subtitle: !Controls.wifiAvailable ? (Controls.wiredName ? "Wired" : "No adapter") : !Controls.wifiEnabled ? "Off" : Controls.wifiSsid || "Not connected"
                        on: Controls.wifiEnabled && Controls.wifiAvailable
                        available: Controls.wifiAvailable
                        hasDetail: true
                        onToggled: Controls.setWifiEnabled(!Controls.wifiEnabled)
                        onDetail: { root.detail = "wifi"; Controls.scanWifi() }
                    }
                    Tile {
                        Layout.fillWidth: true; Layout.preferredWidth: 1
                        icon: Controls.btPowered ? "network-bluetooth-symbolic" : "network-bluetooth-inactive-symbolic"
                        title: "Bluetooth"
                        implicitHeight: root.tileH
                        readonly property var connected: Controls.btDevices.filter(d => d.connected)
                        subtitle: !Controls.btAvailable ? "No adapter" : !Controls.btPowered ? "Off" : connected.length ? connected.map(d => d.name).join(", ") : "On"
                        on: Controls.btPowered
                        available: Controls.btAvailable
                        hasDetail: true
                        onToggled: Controls.setBtPowered(!Controls.btPowered)
                        onDetail: root.detail = "bt"
                    }
                    Tile {
                        Layout.fillWidth: true; Layout.preferredWidth: 1
                        icon: "notifications-disabled"
                        title: "Do not disturb"
                        implicitHeight: root.tileH
                        subtitle: Controls.doNotDisturb ? "Popups are silenced" : "Off"
                        on: Controls.doNotDisturb
                        onToggled: Controls.setDoNotDisturb(!Controls.doNotDisturb)
                    }
                    Tile {
                        Layout.fillWidth: true; Layout.preferredWidth: 1
                        icon: "redshift-status-on"
                        title: "Night light"
                        implicitHeight: root.tileH
                        subtitle: !Controls.nightLightAvailable ? "Unavailable" : Controls.nightLightOn ? "On" : "Off"
                        on: Controls.nightLightOn
                        available: Controls.nightLightAvailable
                        onToggled: Controls.toggleNightLight()
                    }
                    Tile {
                        Layout.fillWidth: true; Layout.preferredWidth: 1
                        icon: Controls.keepAwake ? "system-suspend-inhibited" : "system-suspend-uninhibited"
                        title: "Keep awake"
                        implicitHeight: root.tileH
                        subtitle: Controls.keepAwake ? "No sleep or screen lock" : "Off"
                        on: Controls.keepAwake
                        onToggled: Controls.setKeepAwake(!Controls.keepAwake)
                    }
                    Tile {
                        Layout.fillWidth: true; Layout.preferredWidth: 1
                        icon: Volume.micMuted ? "microphone-sensitivity-muted" : "microphone-sensitivity-high"
                        title: "Microphone"
                        implicitHeight: root.tileH
                        subtitle: !Volume.micAvailable ? "None" : Volume.micMuted ? "Muted" : "On"
                        on: Volume.micAvailable && !Volume.micMuted
                        available: Volume.micAvailable
                        onToggled: Volume.toggleMic()
                    }
                    // Burn-It: a throwaway sandboxed workspace. Tap to start one; while it runs,
                    // tap to choose how to end it (nothing is wiped without a second click).
                    Tile {
                        Layout.fillWidth: true; Layout.preferredWidth: 1
                        implicitHeight: root.tileH
                        icon: "qrc:/assets/icons/flame.svg"
                        title: "Burn-It"
                        subtitle: !BurnIt.available ? "Not installed"
                                : BurnIt.busy === "start" ? "Starting…"
                                : BurnIt.busy === "burn" ? "Burning…"
                                : BurnIt.active ? BurnIt.current.profile + " · " + root.since(BurnIt.current.created)
                                    + (BurnIt.current.size >= 0 ? " · " + root.bytes(BurnIt.current.size) : "")
                                : "Off"
                        on: BurnIt.active
                        available: BurnIt.available
                        hasDetail: true
                        onToggled: if (BurnIt.active) root.detail = "burn"; else if (BurnIt.busy === "") BurnIt.start()
                        onDetail: { root.detail = "burn"; BurnIt.refresh() }
                    }
                    Tile {
                        Layout.fillWidth: true; Layout.preferredWidth: 1
                        implicitHeight: root.tileH
                        icon: "system-shutdown"
                        title: "Power"
                        subtitle: "Lock, sleep, restart…"
                        hasDetail: true
                        onToggled: root.detail = "power"
                        onDetail: root.detail = "power"
                    }
                }

                Item { Layout.fillHeight: true }
            }

            // ---- detail lists
            ColumnLayout {
                anchors.fill: parent
                visible: root.detail === "wifi" || root.detail === "bt" || root.detail === "audio"
                spacing: 6 * Theme.s
                RowLayout {
                    Layout.fillWidth: true
                    IconButton { icon: "go-previous"; tip: "Back"; onClicked: root.detail = "" }
                    Text { text: root.detail === "wifi" ? "Wi-Fi" : root.detail === "bt" ? "Bluetooth" : "Sound output"; color: Theme.text; font.pixelSize: Theme.fontTitle; font.weight: Font.DemiBold }
                    Item { Layout.fillWidth: true }
                    IconButton { visible: root.detail === "wifi"; icon: "view-refresh"; tip: "Scan"; enabled: !Controls.scanning; onClicked: Controls.scanWifi() }
                    IconButton {
                        icon: "configure"; tip: "Open in System Settings"
                        onClicked: { Controls.openSettings(root.detail === "wifi" ? "kcm_networkmanagement" : root.detail === "bt" ? "kcm_bluetooth" : "kcm_pulseaudio"); Notch.close() }
                    }
                }
                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 4 * Theme.s
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    model: root.detail === "wifi" ? Controls.networks : root.detail === "bt" ? Controls.btDevices : root.detail === "audio" ? Volume.outputs : []
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool isOn: root.detail === "wifi" ? modelData.active : root.detail === "bt" ? modelData.connected : modelData["default"]
                        width: ListView.view.width - 6 * Theme.s
                        height: 40 * Theme.s
                        radius: 10 * Theme.s
                        color: isOn ? Theme.alpha(Theme.accent, 0.18) : rowMouse.containsMouse ? Theme.cardHover : Theme.card
                        IconGlyph {
                            id: rowIcon
                            anchors { left: parent.left; leftMargin: 10 * Theme.s; verticalCenter: parent.verticalCenter }
                            size: 16 * Theme.s
                            color: parent.isOn ? Theme.accent : Theme.text
                            name: root.detail === "wifi" ? root.wifiIcon(modelData.signal) : root.detail === "bt" ? "network-bluetooth-symbolic" : (modelData.label.toLowerCase().indexOf("head") >= 0 ? "audio-headphones" : "audio-speakers")
                        }
                        Text {
                            anchors { left: rowIcon.right; leftMargin: 10 * Theme.s; right: stateText.left; rightMargin: 8 * Theme.s; verticalCenter: parent.verticalCenter }
                            text: root.detail === "wifi" ? modelData.ssid : root.detail === "bt" ? modelData.name : modelData.label
                            elide: Text.ElideRight
                            color: Theme.text
                            font.pixelSize: Theme.fontBody
                            font.weight: parent.isOn ? Font.DemiBold : Font.Normal
                        }
                        Text {
                            id: stateText
                            anchors { right: parent.right; rightMargin: 12 * Theme.s; verticalCenter: parent.verticalCenter }
                            text: parent.isOn ? (root.detail === "audio" ? "In use" : rowMouse.containsMouse ? "Disconnect" : "Connected")
                                : (root.detail === "wifi" && modelData.secure ? "🔒 " : "") + (rowMouse.containsMouse ? (root.detail === "audio" ? "Use" : "Connect") : "")
                            color: parent.isOn ? Theme.accent : Theme.dim
                            font.pixelSize: Theme.fontSmall
                        }
                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.detail === "wifi") { if (parent.isOn) Controls.disconnectWifi(); else Controls.connectWifi(modelData.ssid) }
                                else if (root.detail === "bt") Controls.toggleBtDevice(modelData.mac, modelData.connected)
                                else Volume.setOutput(modelData.name)
                            }
                        }
                    }
                }
                Text {
                    visible: (root.detail === "wifi" && Controls.networks.length === 0) || (root.detail === "bt" && Controls.btDevices.length === 0)
                    text: root.detail === "wifi" ? (Controls.scanning ? "Scanning…" : "No networks found") : "No paired devices. Pair new ones in System Settings."
                    color: Theme.dim; font.pixelSize: Theme.fontBody
                }
            }

            // ---- Burn-It: the running session and how to end it
            ColumnLayout {
                anchors.fill: parent
                visible: root.detail === "burn"
                spacing: 6 * Theme.s
                RowLayout {
                    Layout.fillWidth: true
                    IconButton { icon: "go-previous"; tip: "Back"; onClicked: root.detail = "" }
                    Text { text: "Burn-It"; color: Theme.text; font.pixelSize: Theme.fontTitle; font.weight: Font.DemiBold }
                    Item { Layout.fillWidth: true }
                    Text {
                        visible: BurnIt.active
                        text: BurnIt.current.storage === "ram" ? "in RAM" : "on disk"
                        color: Theme.faint; font.pixelSize: Theme.fontSmall
                    }
                }
                // Off: pick a profile to start
                Flow {
                    Layout.fillWidth: true
                    visible: !BurnIt.active
                    spacing: 6 * Theme.s
                    Repeater {
                        model: BurnIt.profiles
                        PillButton {
                            text: modelData + (modelData === BurnIt.defaultProfile ? " · default" : "")
                            primary: modelData === BurnIt.defaultProfile
                            enabled: BurnIt.busy === ""
                            onClicked: BurnIt.start(modelData)
                        }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    visible: !BurnIt.active
                    wrapMode: Text.Wrap
                    text: BurnIt.busy === "start" ? "Starting the sandbox…"
                        : "A sandboxed workspace with its own home folder, terminal and browser. Your real files and logins are not visible inside. Everything is wiped when you turn it off."
                    color: Theme.dim; font.pixelSize: Theme.fontSmall
                }
                // On: what is running
                Rectangle {
                    Layout.fillWidth: true
                    visible: BurnIt.active
                    implicitHeight: infoCol.implicitHeight + 16 * Theme.s
                    radius: Theme.radiusCard
                    color: Theme.card
                    Frost {}
                    Column {
                        id: infoCol
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 10 * Theme.s }
                        spacing: 2 * Theme.s
                        Text { text: (BurnIt.current.profile || "") + " · running " + root.since(BurnIt.current.created || 0); color: Theme.text; font.pixelSize: Theme.fontBody; font.weight: Font.DemiBold }
                        Text {
                            text: (BurnIt.current.size >= 0 ? root.bytes(BurnIt.current.size) + " written" : "measuring…")
                                  + (BurnIt.sessions.length > 1 ? " · " + BurnIt.sessions.length + " sessions" : "")
                                  + (BurnIt.current.aliases > 0 ? " · " + BurnIt.current.aliases + " alias(es)" : "")
                            color: Theme.dim; font.pixelSize: Theme.fontSmall
                        }
                    }
                }
                // Identity of the session browser
                RowLayout {
                    Layout.fillWidth: true
                    visible: BurnIt.active
                    spacing: 6 * Theme.s
                    Text { text: "Browser"; color: Theme.dim; font.pixelSize: Theme.fontSmall }
                    Item { Layout.fillWidth: true }
                    Repeater {
                        model: [["burner", "Burner"], ["personal", "Personal"]]
                        Rectangle {
                            readonly property bool sel: BurnIt.current.identity === modelData[0]
                            implicitWidth: idText.implicitWidth + 20 * Theme.s
                            implicitHeight: 26 * Theme.s
                            radius: height / 2
                            color: sel ? Theme.alpha(Theme.accent, 0.25) : idMouse.containsMouse ? Theme.cardHover : Theme.card
                            border.color: sel ? Theme.accent : Theme.stroke
                            Text { id: idText; anchors.centerIn: parent; text: modelData[1]; color: Theme.text; font.pixelSize: Theme.fontSmall; font.weight: parent.sel ? Font.DemiBold : Font.Normal }
                            MouseArea { id: idMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: if (!parent.sel && BurnIt.busy === "") BurnIt.setIdentity(modelData[0]) }
                        }
                    }
                }
                Item { Layout.fillHeight: true }
                Text {
                    Layout.fillWidth: true
                    visible: BurnIt.error !== ""
                    text: BurnIt.error
                    wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                    color: Theme.danger; font.pixelSize: Theme.fontSmall
                }
                // Turn off: two ways, both explicit
                RowLayout {
                    Layout.fillWidth: true
                    visible: BurnIt.active
                    spacing: 6 * Theme.s
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 32 * Theme.s
                        radius: height / 2
                        color: keepMouse.containsMouse ? Theme.cardHover : Theme.card
                        border.color: Theme.stroke
                        Text { anchors.centerIn: parent; text: "Keep files…"; color: Theme.text; font.pixelSize: Theme.fontSmall + 1; font.weight: Font.Medium }
                        MouseArea { id: keepMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: { BurnIt.keepFiles(); Notch.close() } }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 32 * Theme.s
                        radius: height / 2
                        color: burnMouse.containsMouse ? Qt.lighter(Theme.danger, 1.12) : Theme.danger
                        opacity: BurnIt.busy === "" ? 1 : 0.6
                        Row {
                            anchors.centerIn: parent
                            spacing: 6 * Theme.s
                            IconGlyph { name: "qrc:/assets/icons/flame.svg"; size: 13 * Theme.s; color: "white"; anchors.verticalCenter: parent.verticalCenter }
                            Text { text: BurnIt.busy === "burn" ? "Burning…" : "Burn everything"; color: "white"; font.pixelSize: Theme.fontSmall + 1; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
                        }
                        MouseArea { id: burnMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: if (BurnIt.busy === "") BurnIt.burn() }
                    }
                }
            }

            // ---- Power: lock, sleep, log out, restart, shut down
            ColumnLayout {
                anchors.fill: parent
                visible: root.detail === "power"
                spacing: 4 * Theme.s
                RowLayout {
                    Layout.fillWidth: true
                    IconButton { icon: "go-previous"; tip: "Back"; onClicked: root.detail = "" }
                    Text { text: "Power"; color: Theme.text; font.pixelSize: Theme.fontTitle; font.weight: Font.DemiBold }
                }
                Repeater {
                    model: [["lock", "Lock", "system-lock-screen"], ["sleep", "Sleep", "system-suspend"], ["logout", "Log out", "system-log-out"],
                            ["restart", "Restart", "system-reboot"], ["shutdown", "Shut down", "system-shutdown"]]
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 28 * Theme.s
                        radius: 10 * Theme.s
                        color: pMouse.containsMouse ? Theme.cardHover : Theme.card
                        IconGlyph { id: pIcon; name: modelData[2]; size: 14 * Theme.s; color: modelData[0] === "shutdown" ? Theme.danger : Theme.text
                                    anchors { left: parent.left; leftMargin: 10 * Theme.s; verticalCenter: parent.verticalCenter } }
                        Text { anchors { left: pIcon.right; leftMargin: 10 * Theme.s; verticalCenter: parent.verticalCenter }
                               text: modelData[1]; color: modelData[0] === "shutdown" ? Theme.danger : Theme.text; font.pixelSize: Theme.fontBody - 1 }
                        MouseArea { id: pMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: { Notch.close(); Controls.sessionAction(modelData[0]) } }
                    }
                }
                Item { Layout.fillHeight: true }
            }
        }

        // ------------------------------------------------ right: sliders, battery, power mode
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10 * Theme.s

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10 * Theme.s

                BigSlider {
                    visible: Controls.brightnessAvailable
                    Layout.preferredWidth: 52 * Theme.s
                    Layout.fillHeight: true
                    icon: Controls.brightness < 40 ? "brightness-low" : "brightness-high"
                    value: Controls.brightness / 100
                    onMoved: (v) => Controls.setBrightness(Math.max(1, Math.round(v * 100)))
                }
                BigSlider {
                    Layout.preferredWidth: 52 * Theme.s
                    Layout.fillHeight: true
                    icon: Volume.icon
                    value: Volume.level / 100
                    dimmed: Volume.muted
                    label: Volume.muted ? "Muted" : Math.round(shown * 100) + "%"
                    onMoved: (v) => Volume.setLevel(Math.round(v * 100))
                    onTapped: Volume.toggleMute()
                }

                // Battery, power mode, sound output
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 22 * Theme.s
                    color: Theme.card
                    Frost {}
                    ColumnLayout {
                        anchors { fill: parent; margins: 12 * Theme.s }
                        spacing: 4 * Theme.s
                        RowLayout {
                            Layout.fillWidth: true
                            visible: Stats.battery >= 0
                            IconGlyph { name: Stats.charging ? "battery-full-charging" : "battery-good"; size: 16 * Theme.s; color: Stats.battery <= 15 && !Stats.charging ? Theme.danger : Theme.text }
                            Text { text: Stats.battery + "%"; color: Theme.text; font.pixelSize: Theme.fontTitle; font.weight: Font.Bold; font.family: Theme.mono; font.features: { "tnum": 1 } }
                            Item { Layout.fillWidth: true }
                            Text { text: Stats.charging ? "Charging" : Controls.batteryTime; color: Theme.dim; font.pixelSize: Theme.fontSmall }
                        }
                        Item { Layout.preferredHeight: 2 * Theme.s }
                        Repeater {
                            model: [["power-saver", "Power saver", "battery-profile-powersave"], ["balanced", "Balanced", "speedometer"], ["performance", "Performance", "battery-profile-performance"]]
                                .filter(p => Controls.powerProfile !== "" && (Controls.powerProfiles.length === 0 || Controls.powerProfiles.indexOf(p[0]) >= 0))
                            Rectangle {
                                readonly property bool sel: Controls.powerProfile === modelData[0]
                                Layout.fillWidth: true
                                Layout.preferredHeight: 30 * Theme.s
                                radius: height / 2
                                color: sel ? (Theme.light ? Theme.accent : "#ffffff") : segMouse.containsMouse ? Theme.cardHover : "transparent"
                                Behavior on color { ColorAnimation { duration: Theme.dur(140) } }
                                Row {
                                    anchors { left: parent.left; leftMargin: 10 * Theme.s; verticalCenter: parent.verticalCenter }
                                    spacing: 8 * Theme.s
                                    IconGlyph { name: modelData[2]; size: 14 * Theme.s; color: parent.parent.sel ? (Theme.light ? Theme.onAccent : "#1c1c1e") : Theme.dim; anchors.verticalCenter: parent.verticalCenter }
                                    Text { text: modelData[1]; color: parent.parent.sel ? (Theme.light ? Theme.onAccent : "#1c1c1e") : Theme.text; font.pixelSize: Theme.fontSmall + 1; font.weight: parent.parent.sel ? Font.DemiBold : Font.Normal; anchors.verticalCenter: parent.verticalCenter }
                                }
                                MouseArea { id: segMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Controls.setPowerProfile(modelData[0]) }
                            }
                        }
                        Item { Layout.fillHeight: true }
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 30 * Theme.s
                            radius: height / 2
                            color: outMouse.containsMouse ? Theme.cardHover : Theme.alpha(Theme.text, 0.06)
                            IconGlyph { id: outIcon; name: Volume.device.toLowerCase().indexOf("head") >= 0 ? "audio-headphones" : "audio-speakers"; size: 13 * Theme.s; color: Theme.dim; anchors { left: parent.left; leftMargin: 10 * Theme.s; verticalCenter: parent.verticalCenter } }
                            Text { anchors { left: outIcon.right; leftMargin: 8 * Theme.s; right: outChev.left; rightMargin: 4 * Theme.s; verticalCenter: parent.verticalCenter }
                                   text: Volume.device || "Sound output"; elide: Text.ElideRight; color: Theme.text; font.pixelSize: Theme.fontSmall }
                            IconGlyph { id: outChev; name: "go-next"; size: 11 * Theme.s; color: Theme.dim; anchors { right: parent.right; rightMargin: 10 * Theme.s; verticalCenter: parent.verticalCenter } }
                            MouseArea { id: outMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.detail = "audio" }
                        }
                    }
                }
            }
        }
    }
}
