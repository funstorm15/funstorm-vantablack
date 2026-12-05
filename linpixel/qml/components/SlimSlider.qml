import QtQuick
import ".."

// Thin progress/volume bar that grows on hover and can be dragged.
Item {
    id: root
    property real value: 0            // 0..1
    property bool interactive: true
    property color fillColor: Theme.accent
    property bool dragging: mouse.pressed
    property real dragValue: 0
    signal moved(real value)           // while dragging
    signal released(real value)        // on release

    implicitHeight: Math.round(16 * Theme.s)
    readonly property real shown: dragging ? dragValue : Math.max(0, Math.min(1, value))

    Rectangle {
        id: track
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: (mouse.containsMouse || root.dragging) && root.interactive ? 6 * Theme.s : 4 * Theme.s
        radius: height / 2
        color: Theme.alpha(Theme.text, 0.14)
        Behavior on height { NumberAnimation { duration: Theme.dur(120) } }
        Rectangle {
            width: Math.max(parent.height, parent.width * root.shown)
            height: parent.height
            radius: height / 2
            color: root.fillColor
        }
    }
    Rectangle {
        visible: root.interactive && (mouse.containsMouse || root.dragging)
        width: 12 * Theme.s; height: width; radius: width / 2
        color: "white"
        border.color: Theme.alpha("#000", 0.15)
        x: Math.max(0, Math.min(root.width - width, root.width * root.shown - width / 2))
        anchors.verticalCenter: parent.verticalCenter
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        anchors.topMargin: -4; anchors.bottomMargin: -4
        enabled: root.interactive
        hoverEnabled: true
        cursorShape: root.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor
        function at(x) { return Math.max(0, Math.min(1, x / root.width)) }
        onPressed: (e) => { root.dragValue = at(e.x); root.moved(root.dragValue) }
        onPositionChanged: (e) => { if (pressed) { root.dragValue = at(e.x); root.moved(root.dragValue) } }
        onReleased: (e) => root.released(at(e.x))
        onWheel: (w) => { var v = Math.max(0, Math.min(1, root.value + (w.angleDelta.y > 0 ? 0.05 : -0.05))); root.moved(v); root.released(v) }
    }
}
