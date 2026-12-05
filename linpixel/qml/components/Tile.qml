import QtQuick
import Linpixel
import ".."

// A quick-settings tile: tap toggles, the chevron (when `hasDetail`) opens more.
Rectangle {
    id: root
    property string icon
    property string title
    property string subtitle
    property bool on: false
    property bool hasDetail: false
    property bool available: true
    signal toggled()
    signal detail()

    implicitHeight: Math.round(52 * Theme.s)
    radius: Math.round(14 * Theme.s)
    color: !available ? Theme.card : on ? Theme.accent : main.containsMouse ? Theme.cardHover : Theme.card
    opacity: available ? 1 : 0.5
    Behavior on color { ColorAnimation { duration: Theme.dur(140) } }
    Frost {}

    IconGlyph {
        id: glyph
        anchors { left: parent.left; leftMargin: 11 * Theme.s; verticalCenter: parent.verticalCenter }
        name: root.icon
        size: 17 * Theme.s
        color: root.on && root.available ? Theme.onAccent : Theme.text
    }
    Column {
        anchors { left: glyph.right; leftMargin: 9 * Theme.s; right: chevron.visible ? chevron.left : parent.right; rightMargin: chevron.visible ? 0 : 6 * Theme.s; verticalCenter: parent.verticalCenter }
        spacing: 1
        Text { width: parent.width; text: root.title; elide: Text.ElideRight; color: root.on && root.available ? Theme.onAccent : Theme.text; font.pixelSize: Theme.fontBody - 1; font.weight: Font.DemiBold }
        Text { width: parent.width; visible: text !== ""; text: root.subtitle; elide: Text.ElideRight; color: root.on && root.available ? Theme.alpha(Theme.onAccent, 0.75) : Theme.dim; font.pixelSize: Theme.fontSmall }
    }
    MouseArea { id: main; anchors.fill: parent; hoverEnabled: true; enabled: root.available; cursorShape: Qt.PointingHandCursor; onClicked: root.toggled() }
    Rectangle {
        id: chevron
        visible: root.hasDetail && root.available
        width: 24 * Theme.s
        anchors { right: parent.right; top: parent.top; bottom: parent.bottom; margins: 4 * Theme.s }
        radius: Math.round(10 * Theme.s)
        color: chevMouse.containsMouse ? Theme.alpha(root.on ? Theme.onAccent : Theme.text, 0.15) : "transparent"
        IconGlyph { anchors.centerIn: parent; name: "go-next"; size: 12 * Theme.s; color: root.on ? Theme.onAccent : Theme.dim }
        MouseArea { id: chevMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.detail() }
    }
}
