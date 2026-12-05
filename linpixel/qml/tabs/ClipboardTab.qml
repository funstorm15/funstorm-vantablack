import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Linpixel
import "../components"
import ".."

ColumnLayout {
    id: root
    spacing: 8 * Theme.s
    property string filter: "all"
    property string query: ""
    property string copiedId: ""

    readonly property var shown: Clipboard.items.filter(i =>
        (filter === "all" || (filter === "pinned" ? i.pinned : i.kind === filter))
        && (query === "" || (i.kind !== "image" && i.text.toLowerCase().indexOf(query.toLowerCase()) >= 0)))

    function copy(item) {
        Clipboard.copy(item.id)
        copiedId = item.id
        copiedTimer.restart()
    }
    Timer { id: copiedTimer; interval: 900; onTriggered: { root.copiedId = ""; Notch.close() } }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6 * Theme.s
        FieldBox {
            id: search
            Layout.fillWidth: true
            Layout.minimumWidth: 110 * Theme.s
            Layout.maximumWidth: 220 * Theme.s
            placeholder: "Search"
            onTextChanged: root.query = text
            onAccepted: if (root.shown.length) root.copy(root.shown[0])
        }
        Repeater {
            model: [["all", "All"], ["text", "Text"], ["code", "Code"], ["link", "Links"], ["image", "Images"], ["pinned", "Pinned"]]
            Chip { text: modelData[1]; checked: root.filter === modelData[0]; onClicked: root.filter = modelData[0] }
        }
        IconButton { icon: "edit-clear-history"; tip: "Clear (keeps pinned)"; visible: Clipboard.count > 0; onClicked: Clipboard.clear() }
    }

    Placeholder {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: root.shown.length === 0
        icon: "edit-paste"
        title: !Config.clipboardEnabled ? "Clipboard history is off" : Clipboard.count === 0 ? "Nothing copied yet" : "No matches"
        message: !Config.clipboardEnabled ? "Turn it on in Settings, Clipboard." : Clipboard.count === 0 ? "Copy text, code, links or images and they show up here. Password managers are skipped." : ""
    }

    ListView {
        id: list
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: root.shown.length > 0
        clip: true
        spacing: 6 * Theme.s
        model: root.shown
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        delegate: Rectangle {
            id: row
            required property var modelData
            width: list.width - 8 * Theme.s
            height: modelData.kind === "image" ? 84 * Theme.s : Math.min(76 * Theme.s, Math.max(46 * Theme.s, txt.implicitHeight + 22 * Theme.s))
            radius: 12 * Theme.s
            color: rowMouse.containsMouse ? Theme.cardHover : Theme.card
            border.color: root.copiedId === modelData.id ? Theme.accent : "transparent"
            Behavior on color { ColorAnimation { duration: Theme.dur(100) } }

            MouseArea { id: rowMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.copy(row.modelData) }

            Rectangle {
                id: kindBadge
                width: 28 * Theme.s; height: width; radius: 8 * Theme.s
                anchors { left: parent.left; leftMargin: 10 * Theme.s; verticalCenter: parent.verticalCenter }
                color: modelData.kind === "color" ? modelData.text.trim() : Theme.alpha(Theme.accent, 0.15)
                visible: modelData.kind !== "image"
                IconGlyph {
                    anchors.centerIn: parent
                    visible: modelData.kind !== "color"
                    name: modelData.kind === "code" ? "code-context" : modelData.kind === "link" ? "link" : "text-x-generic"
                    size: 14 * Theme.s
                    color: Theme.accent
                }
            }
            Image {
                id: thumb
                visible: modelData.kind === "image"
                anchors { left: parent.left; leftMargin: 10 * Theme.s; verticalCenter: parent.verticalCenter }
                height: parent.height - 16 * Theme.s
                width: Math.min(160 * Theme.s, height * 2)
                fillMode: Image.PreserveAspectFit
                horizontalAlignment: Image.AlignLeft
                source: modelData.kind === "image" ? "image://clip/" + modelData.id : ""
                sourceSize.height: height * 2
                asynchronous: true
            }
            Text {
                id: txt
                anchors { left: modelData.kind === "image" ? thumb.left : kindBadge.right; leftMargin: (modelData.kind === "image" ? thumb.paintedWidth : 0) + 10 * Theme.s; right: actions.left; rightMargin: 8 * Theme.s; verticalCenter: parent.verticalCenter }
                text: root.copiedId === modelData.id ? "Copied" : modelData.kind === "image" ? modelData.text : modelData.preview
                color: root.copiedId === modelData.id ? Theme.accent : Theme.text
                font.pixelSize: Theme.fontBody
                font.family: modelData.kind === "code" ? "monospace" : ""
                elide: Text.ElideRight
                wrapMode: modelData.kind === "code" ? Text.NoWrap : Text.Wrap
                maximumLineCount: modelData.kind === "code" ? 3 : 2
                textFormat: Text.PlainText
            }
            Row {
                id: actions
                anchors { right: parent.right; rightMargin: 8 * Theme.s; verticalCenter: parent.verticalCenter }
                spacing: 2 * Theme.s
                Text { text: Theme.timeAgo(modelData.time); color: Theme.faint; font.pixelSize: Theme.fontSmall; anchors.verticalCenter: parent.verticalCenter; visible: !rowMouse.containsMouse && !modelData.pinned; rightPadding: 6 * Theme.s }
                IconButton { visible: rowMouse.containsMouse && modelData.kind === "link"; icon: "internet-web-browser"; tip: "Open link"; onClicked: { Shell.openUrl(modelData.text.trim()); Notch.close() } }
                IconButton { visible: rowMouse.containsMouse || modelData.pinned; icon: "window-pin"; tip: modelData.pinned ? "Unpin" : "Pin"; checked: modelData.pinned; onClicked: Clipboard.togglePin(modelData.id) }
                IconButton { visible: rowMouse.containsMouse; icon: "edit-delete"; tip: "Remove"; onClicked: Clipboard.remove(modelData.id) }
            }
        }
    }
    Component.onCompleted: search.input.forceActiveFocus()
    Connections {
        target: Notch
        function onTabChanged() { if (Notch.tab === "clipboard" && Notch.expanded) search.input.forceActiveFocus() }
    }
}
