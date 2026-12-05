import QtQuick
import Linpixel
import "components"

// A transient widening of the pill: a notification, the volume, a new track, an agent.
Item {
    id: root
    property var info: null
    readonly property string kind: info ? (info.kind || "") : ""

    // Volume: a wide iOS-style bar filling the peek.
    BigSlider {
        visible: root.kind === "volume"
        vertical: false
        alwaysShowLabel: true
        anchors { fill: parent; margins: 5 * Theme.s }
        icon: Volume.icon
        value: Volume.level / 100
        dimmed: Volume.muted
        label: Volume.muted ? "Muted" : Volume.level + "%"
        onMoved: (v) => { Volume.setLevel(Math.round(v * 100)); Notch.showPeek({ kind: "volume", seconds: 2 }) }  // open panel: keeps the bubble up
        onTapped: Volume.toggleMute()
    }

    // Any other level: brightness, microphone, a media player's volume, keyboard backlight.
    BigSlider {
        visible: root.kind === "level"
        vertical: false
        alwaysShowLabel: true
        anchors { fill: parent; margins: 5 * Theme.s }
        icon: root.info && root.info.icon ? root.info.icon : ""
        iconMask: !(root.info && root.info.appIcon)
        value: root.info ? (root.info.value || 0) : 0
        label: root.info ? (root.info.label || Math.round(value * 100) + "%") : ""
        interactive: !!(root.info && root.info.adjust)
        onMoved: (v) => {
            if (root.info && root.info.adjust === "brightness") {
                Controls.setBrightness(Math.max(1, Math.round(v * 100)))
                Notch.showPeek({ kind: "level", icon: "brightness-high", value: v, adjust: "brightness", seconds: 2 })
            }
        }
    }

    // Everything else: icon or artwork, title, subtitle.
    Item {
        visible: root.kind !== "volume" && root.kind !== "level"
        anchors { fill: parent; leftMargin: 10 * Theme.s; rightMargin: 16 * Theme.s }
        Rectangle {
            id: badge
            width: 36 * Theme.s; height: width
            radius: root.kind === "track" ? 8 * Theme.s : width / 2
            anchors.verticalCenter: parent.verticalCenter
            color: root.kind === "track" ? "transparent" : Theme.alpha(root.info && root.info.color ? root.info.color : Theme.accent, 0.2)
            RoundedImage {
                visible: root.kind === "track"
                anchors.fill: parent
                radius: parent.radius
                source: Media.artUrl
                fallbackIcon: Media.playerIcon
            }
            Kirigami_Icon {
                visible: root.kind !== "track"
                anchors.centerIn: parent
                width: 20 * Theme.s; height: width
                name: root.info ? (root.info.icon || "dialog-information") : ""
                tint: root.info && root.info.color ? root.info.color : Theme.accent
            }
        }
        Column {
            anchors { left: badge.right; leftMargin: 10 * Theme.s; right: viz.left; rightMargin: 8 * Theme.s; verticalCenter: parent.verticalCenter }
            spacing: 1
            Text { width: parent.width; text: root.info ? (root.info.title || "") : ""; elide: Text.ElideRight; color: Theme.text; font.pixelSize: Theme.fontBody; font.weight: Font.DemiBold }
            Text { width: parent.width; visible: text !== ""; text: root.info ? (root.info.subtitle || "") : ""; elide: Text.ElideRight; maximumLineCount: 1; color: Theme.dim; font.pixelSize: Theme.fontSmall + 1 }
        }
        SpectrumView {
            id: viz
            visible: root.kind === "track"
            width: visible ? Math.round(84 * Theme.s) : 0
            height: Math.round(30 * Theme.s)
            running: visible && Media.playing
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        }
    }
}
