import QtQuick
import ".."

// A Home card: rounded surface with an optional title. Children go in the body.
Rectangle {
    id: root
    property string title
    property bool hoverable: false
    default property alias body: content.data
    property alias contentItem: content
    radius: Theme.radiusCard
    color: hoverable && hover.hovered ? Theme.cardHover : Theme.card
    border.width: Theme.blur ? 1 : 0
    border.color: Theme.alpha("#ffffff", Theme.light ? 0.22 : 0.08)
    Behavior on color { ColorAnimation { duration: Theme.dur(120) } }
    HoverHandler { id: hover; enabled: root.hoverable }

    Frost {}

    Text {
        id: titleText
        visible: root.title !== ""
        text: root.title
        color: Theme.dim
        font.pixelSize: Theme.fontSmall
        font.weight: Font.DemiBold
        anchors { left: parent.left; top: parent.top; leftMargin: Theme.pad * 0.85; topMargin: Theme.pad * 0.7 }
    }
    Item {
        id: content
        anchors {
            fill: parent
            margins: Theme.pad * 0.85
            topMargin: root.title !== "" ? titleText.height + Theme.pad * 1.1 : Theme.pad * 0.85
        }
    }
}
