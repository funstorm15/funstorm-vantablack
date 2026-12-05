import QtQuick
import ".."

Rectangle {
    id: root
    property string text
    property string icon
    property bool primary: false
    signal clicked()
    implicitHeight: Math.round(30 * Theme.s)
    implicitWidth: row.implicitWidth + 24 * Theme.s
    radius: height / 2
    color: primary ? (mouse.pressed ? Qt.darker(Theme.accent, 1.15) : mouse.containsMouse ? Qt.lighter(Theme.accent, 1.08) : Theme.accent)
                   : (mouse.pressed ? Theme.cardHover : mouse.containsMouse ? Theme.cardHover : Theme.card)
    opacity: enabled ? 1 : 0.45
    Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6 * Theme.s
        IconGlyph { visible: root.icon !== ""; name: root.icon; size: 14 * Theme.s; color: root.primary ? Theme.onAccent : Theme.text; anchors.verticalCenter: parent.verticalCenter }
        Text { text: root.text; color: root.primary ? Theme.onAccent : Theme.text; font.pixelSize: Theme.fontBody; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
    }
    MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.clicked() }
}
