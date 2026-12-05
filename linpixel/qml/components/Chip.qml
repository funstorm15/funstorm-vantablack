import QtQuick
import ".."

Rectangle {
    id: root
    property string text
    property string icon
    property bool checked: false
    signal clicked()
    implicitHeight: Math.round(26 * Theme.s)
    implicitWidth: row.implicitWidth + 20 * Theme.s
    radius: height / 2
    color: checked ? Theme.accent : mouse.containsMouse ? Theme.cardHover : Theme.card
    Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 5 * Theme.s
        IconGlyph { visible: root.icon !== ""; name: root.icon; size: 13 * Theme.s; color: root.checked ? Theme.onAccent : Theme.dim; anchors.verticalCenter: parent.verticalCenter }
        Text { text: root.text; color: root.checked ? Theme.onAccent : Theme.text; font.pixelSize: Theme.fontSmall + 1; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
    }
    MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.clicked() }
}
