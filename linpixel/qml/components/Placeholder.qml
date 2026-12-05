import QtQuick
import QtQuick.Layouts
import ".."

// Explicit empty / unavailable state: never show 0% or a blank list instead.
ColumnLayout {
    id: root
    property string icon: "dialog-information"
    property string title
    property string message
    property string actionText
    property bool showIcon: true
    signal action()
    spacing: 6 * Theme.s
    // Inside a layout it is only as wide as its text, so center it there.
    Layout.alignment: Qt.AlignCenter
    IconGlyph { Layout.alignment: Qt.AlignHCenter; visible: root.showIcon; name: root.icon; size: 30 * Theme.s; color: Theme.faint }
    Text { Layout.alignment: Qt.AlignHCenter; text: root.title; color: Theme.text; font.pixelSize: Theme.fontTitle; font.weight: Font.DemiBold; visible: text !== "" }
    Text {
        Layout.alignment: Qt.AlignHCenter
        Layout.maximumWidth: 380 * Theme.s
        text: root.message; color: Theme.dim; font.pixelSize: Theme.fontBody
        wrapMode: Text.WordWrap; horizontalAlignment: Text.AlignHCenter; visible: text !== ""
    }
    PillButton { Layout.alignment: Qt.AlignHCenter; Layout.topMargin: 6 * Theme.s; visible: root.actionText !== ""; text: root.actionText; primary: true; onClicked: root.action() }
}
