import QtQuick
import QtQuick.Effects
import Linpixel
import ".."

// iPhone Control Center style slider: a fat rounded pill whose fill rises (or grows from the
// left) inside a translucent track, with the icon inside. Dragging is relative, like iOS: a
// press never jumps the value; a tap without dragging emits `tapped` (e.g. mute).
Item {
    id: root
    property real value: 0                 // 0..1
    property string icon
    property bool vertical: true
    property bool dimmed: false            // muted: fill turns grey
    property string label: Math.round(shown * 100) + "%"
    property bool showLabel: true
    property bool iconMask: true
    property bool alwaysShowLabel: false
    property bool interactive: true
    signal moved(real value)
    signal tapped()

    readonly property bool active: mouse.pressed
    property real dragValue: 0
    property real shown: active ? dragValue : animatedValue
    property real animatedValue: Math.max(0, Math.min(1, value))
    Behavior on animatedValue { enabled: !root.active && Theme.motion; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

    readonly property color fillColor: dimmed ? Theme.alpha(Theme.text, 0.45) : Theme.light ? Theme.accent : "#ffffff"
    readonly property color iconOnFill: Theme.light ? Theme.onAccent : "#1c1c1e"
    readonly property real radius: Math.min(width, height) * (vertical ? 0.34 : 0.5)

    implicitWidth: vertical ? 72 * Theme.s : 260 * Theme.s
    Frost {}
    implicitHeight: vertical ? 170 * Theme.s : 44 * Theme.s

    scale: active ? 1.035 : 1
    Behavior on scale { enabled: Theme.motion; NumberAnimation { duration: 160; easing.type: Easing.OutBack } }

    // Track and fill, clipped to the rounded shape.
    Item {
        id: body
        anchors.fill: parent
        visible: false
        layer.enabled: true
        // On glass the track needs more body, or a nearly full fill reads as a white slab with a hard cut.
        Rectangle { anchors.fill: parent; color: Theme.light ? Qt.rgba(0, 0, 0, 0.08) : Qt.rgba(1, 1, 1, Theme.blur ? 0.24 : 0.13) }
        Rectangle {
            color: root.fillColor
            Behavior on color { ColorAnimation { duration: Theme.dur(150) } }
            x: 0
            y: root.vertical ? parent.height * (1 - root.shown) : 0
            width: root.vertical ? parent.width : parent.width * root.shown
            height: root.vertical ? parent.height * root.shown : parent.height
        }
    }
    Rectangle {
        id: mask
        anchors.fill: parent
        radius: root.radius
        visible: false
        layer.enabled: true
    }
    MultiEffect {
        anchors.fill: parent
        source: body
        maskEnabled: true
        maskSource: mask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
    }

    // Icon: bottom center (vertical) or left (horizontal); dark when the fill covers it.
    IconGlyph {
        id: glyph
        name: root.icon
        mask: root.iconMask
        size: (root.vertical ? 24 : 18) * Theme.s
        x: root.vertical ? (root.width - width) / 2 : root.height * 0.36
        y: root.vertical ? root.height - height - root.width * 0.3 : (root.height - height) / 2
        readonly property bool covered: root.vertical ? root.shown * root.height > (root.height - y - height / 2)
                                                      : root.shown * root.width > x + width / 2
        color: covered ? root.iconOnFill : Theme.text
        Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
    }
    // Percentage while dragging or hovering.
    Text {
        visible: root.showLabel
        opacity: root.alwaysShowLabel || root.active || mouse.containsMouse ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.dur(150) } }
        text: root.label
        font.pixelSize: Theme.fontSmall + 1
        font.weight: Font.DemiBold
        font.family: Theme.mono; font.features: { "tnum": 1 }
        x: root.vertical ? (root.width - width) / 2 : root.width - width - root.height * 0.4
        y: root.vertical ? root.width * 0.28 : (root.height - height) / 2
        readonly property bool covered: root.vertical ? root.shown * root.height > root.height - y - height / 2
                                                      : root.shown * root.width > x + width / 2
        color: covered ? root.iconOnFill : Theme.text
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: root.interactive
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        preventStealing: true
        property real startValue: 0
        property real startPos: 0
        property bool moved: false
        onPressed: (e) => {
            startValue = root.animatedValue
            startPos = root.vertical ? e.y : e.x
            moved = false
            root.dragValue = startValue
        }
        onPositionChanged: (e) => {
            if (!pressed) return
            var delta = root.vertical ? (startPos - e.y) / root.height : (e.x - startPos) / root.width
            if (Math.abs(delta) > 0.01) moved = true
            var v = Math.max(0, Math.min(1, startValue + delta))
            if (v !== root.dragValue) { root.dragValue = v; root.moved(v) }
        }
        onReleased: if (!moved) root.tapped()
        onWheel: (w) => {
            var v = Math.max(0, Math.min(1, root.value + (w.angleDelta.y > 0 ? 0.05 : -0.05)))
            root.moved(v)
        }
    }
}
