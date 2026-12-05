import QtQuick
import QtQuick.Controls
import Linpixel
import ".."

// Round icon button with hover/pressed states and a tooltip (also its accessible name).
Item {
    id: root
    property string icon
    property string tip
    property bool checked: false
    property bool accentWhenChecked: true
    property color color: checked && accentWhenChecked ? Theme.accent : Theme.text
    property real size: Math.round(30 * Theme.s)
    property real iconSize: Math.round(16 * Theme.s)
    property alias hovered: mouse.containsMouse
    property bool filled: false
    signal clicked()

    implicitWidth: size
    implicitHeight: size
    Accessible.role: Accessible.Button
    Accessible.name: tip

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.filled ? Theme.accent
             : mouse.pressed ? Theme.cardHover
             : (mouse.containsMouse || (root.checked && !root.accentWhenChecked)) ? Theme.card : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
    }
    IconGlyph {
        anchors.centerIn: parent
        size: root.iconSize
        name: root.icon
        color: root.filled ? Theme.onAccent : root.color
        opacity: root.enabled ? 1 : 0.35
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
    ToolTip.visible: tip !== "" && mouse.containsMouse
    ToolTip.delay: 600
    ToolTip.text: tip
}
