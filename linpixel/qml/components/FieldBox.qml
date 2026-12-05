import QtQuick
import ".."

// Rounded single-line text input used inside the notch.
Rectangle {
    id: root
    property alias text: input.text
    property alias input: input
    property string placeholder
    property string icon: "search"
    signal accepted()
    implicitHeight: Math.round(32 * Theme.s)
    radius: height / 2
    color: Theme.card
    border.color: input.activeFocus ? Theme.alpha(Theme.accent, 0.7) : Theme.stroke
    border.width: 1
    IconGlyph { id: glyph; name: root.icon; size: 14 * Theme.s; color: Theme.faint; anchors { left: parent.left; leftMargin: 11 * Theme.s; verticalCenter: parent.verticalCenter } }
    TextInput {
        id: input
        anchors { left: glyph.right; right: clear.left; leftMargin: 8 * Theme.s; rightMargin: 4; verticalCenter: parent.verticalCenter }
        color: Theme.text
        selectionColor: Theme.accent
        selectedTextColor: Theme.onAccent
        font.pixelSize: Theme.fontBody
        clip: true
        onAccepted: root.accepted()
        Keys.onEscapePressed: (e) => { if (text !== "") { text = ""; e.accepted = true } else e.accepted = false }
        Text { visible: !input.text && !input.preeditText; text: root.placeholder; color: Theme.faint; font: input.font; anchors.verticalCenter: parent.verticalCenter }
    }
    IconButton { id: clear; visible: input.text !== ""; icon: "edit-clear"; size: 24 * Theme.s; iconSize: 12 * Theme.s; anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter } onClicked: input.text = "" }
    MouseArea { anchors.fill: parent; z: -1; onClicked: input.forceActiveFocus() }
}
