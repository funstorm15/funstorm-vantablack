import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Linpixel
import "../components"
import ".."

// The file shelf. Drop files on the notch (or here); drag them out to any app later.
ColumnLayout {
    id: root
    spacing: 8 * Theme.s
    property var selected: []

    function isSelected(p) { return selected.indexOf(p) >= 0 }
    function toggleSelect(p) {
        var s = selected.slice()
        var i = s.indexOf(p)
        if (i >= 0) s.splice(i, 1); else s.push(p)
        selected = s
    }
    readonly property var targets: selected.length ? selected : Shelf.items.filter(i => i.exists).map(i => i.path)

    RowLayout {
        Layout.fillWidth: true
        visible: Shelf.count > 0
        spacing: 6 * Theme.s
        Text {
            text: root.selected.length ? root.selected.length + " selected" : Shelf.count + (Shelf.count === 1 ? " file" : " files")
            color: Theme.dim; font.pixelSize: Theme.fontBody
        }
        Item { Layout.fillWidth: true }
        PillButton {
            visible: Shell.kdeConnect
            icon: "kdeconnect"
            text: root.selected.length ? "Send selected to phone" : "Send all to phone"
            onClicked: { Shelf.refreshDevices(); deviceMenu.open() }
            Menu {
                id: deviceMenu
                y: parent.height + 4
                onOpened: Notch.hold()
                onClosed: Notch.release()
                Repeater {
                    model: Shelf.devices
                    MenuItem { text: modelData.name; icon.name: "smartphone"; onTriggered: Shelf.sendToDevice(modelData.id, root.targets) }
                }
                MenuItem { visible: Shelf.devices.length === 0; enabled: false; text: "No reachable KDE Connect device" }
            }
        }
        PillButton { visible: root.selected.length > 0; text: "Deselect"; onClicked: root.selected = [] }
        IconButton { icon: "edit-clear-all"; tip: "Clear shelf (files are not touched)"; onClicked: { Shelf.clear(); root.selected = [] } }
    }

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true

        Rectangle {
            anchors.fill: parent
            radius: Theme.radiusCard
            color: drop.containsDrag ? Theme.alpha(Theme.accent, 0.12) : "transparent"
            border.color: drop.containsDrag ? Theme.accent : Theme.stroke
            border.width: Shelf.count === 0 || drop.containsDrag ? 2 : 0
            visible: Shelf.count === 0 || drop.containsDrag
            Placeholder {
                anchors.centerIn: parent
                icon: "folder-download"
                title: drop.containsDrag ? "Drop to add" : "Drop files on the notch"
                message: drop.containsDrag ? "" : "They wait here until you drag them into another app. Only links are kept, your files are never moved or copied."
            }
        }

        GridView {
            id: grid
            anchors.fill: parent
            visible: Shelf.count > 0 && !drop.containsDrag
            clip: true
            cellWidth: Math.floor(width / Math.max(1, Math.floor(width / (112 * Theme.s))))
            cellHeight: 112 * Theme.s
            model: Shelf.items
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
            delegate: Item {
                id: cell
                required property var modelData
                width: grid.cellWidth
                height: grid.cellHeight

                Rectangle {
                    id: tile
                    anchors { fill: parent; margins: 4 * Theme.s }
                    radius: 12 * Theme.s
                    color: root.isSelected(cell.modelData.path) ? Theme.alpha(Theme.accent, 0.2) : mouse.containsMouse ? Theme.cardHover : Theme.card
                    border.color: root.isSelected(cell.modelData.path) ? Theme.accent : "transparent"
                    opacity: cell.modelData.exists ? 1 : 0.45

                    Drag.active: dragHandler.active
                    Drag.dragType: Drag.Automatic
                    Drag.supportedActions: Qt.CopyAction | Qt.MoveAction | Qt.LinkAction
                    Drag.mimeData: { "text/uri-list": Shelf.uriList(root.isSelected(cell.modelData.path) ? root.selected : [cell.modelData.path]) }
                    Drag.onDragStarted: Notch.hold()
                    Drag.onDragFinished: Notch.release()

                    Item {
                        id: preview
                        anchors { top: parent.top; topMargin: 10 * Theme.s; horizontalCenter: parent.horizontalCenter }
                        width: 56 * Theme.s; height: 56 * Theme.s
                        RoundedImage {
                            anchors.fill: parent
                            visible: cell.modelData.isImage
                            radius: 8 * Theme.s
                            source: cell.modelData.isImage ? cell.modelData.url : ""
                            fallbackIcon: "image-x-generic"
                        }
                        IconGlyph { anchors.fill: parent; visible: !cell.modelData.isImage; name: cell.modelData.icon; mask: false; size: 56 * Theme.s }
                    }
                    Text {
                        anchors { top: preview.bottom; topMargin: 6 * Theme.s; left: parent.left; right: parent.right; leftMargin: 6 * Theme.s; rightMargin: 6 * Theme.s }
                        text: cell.modelData.name
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideMiddle
                        color: Theme.text
                        font.pixelSize: Theme.fontSmall
                    }
                    Text {
                        anchors { bottom: parent.bottom; bottomMargin: 6 * Theme.s; horizontalCenter: parent.horizontalCenter }
                        text: cell.modelData.exists ? cell.modelData.size : "Missing"
                        color: cell.modelData.exists ? Theme.faint : Theme.danger
                        font.pixelSize: Theme.fontSmall - 1
                    }
                    DragHandler { id: dragHandler; enabled: cell.modelData.exists; target: null }
                    MouseArea {
                        id: mouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.OpenHandCursor
                        onClicked: (e) => {
                            if (e.button === Qt.RightButton) { ctx.popup(); return }
                            if (e.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) root.toggleSelect(cell.modelData.path)
                            else if (root.selected.length) root.toggleSelect(cell.modelData.path)
                        }
                        onDoubleClicked: { Shelf.open(cell.modelData.path); Notch.close() }
                    }
                    IconButton {
                        visible: mouse.containsMouse
                        anchors { right: parent.right; top: parent.top; margins: 2 * Theme.s }
                        size: 22 * Theme.s; iconSize: 11 * Theme.s
                        icon: "window-close"; tip: "Remove from shelf"
                        onClicked: Shelf.remove(cell.modelData.path)
                    }
                    Menu {
                        id: ctx
                        onOpened: Notch.hold()
                        onClosed: Notch.release()
                        MenuItem { text: "Open"; icon.name: "document-open"; onTriggered: { Shelf.open(cell.modelData.path); Notch.close() } }
                        MenuItem { text: "Show in folder"; icon.name: "folder-open"; onTriggered: { Shelf.reveal(cell.modelData.path); Notch.close() } }
                        MenuItem { text: "Copy path"; icon.name: "edit-copy"; onTriggered: Shell.copyText(cell.modelData.path) }
                        MenuItem { text: root.isSelected(cell.modelData.path) ? "Deselect" : "Select"; icon.name: "edit-select"; onTriggered: root.toggleSelect(cell.modelData.path) }
                        MenuSeparator {}
                        MenuItem { text: "Remove from shelf"; icon.name: "list-remove"; onTriggered: Shelf.remove(cell.modelData.path) }
                    }
                }
            }
        }

        DropArea {
            id: drop
            anchors.fill: parent
            keys: ["text/uri-list"]
            onDropped: (d) => { if (d.hasUrls) Shelf.addUrls(d.urls); d.acceptProposedAction() }
        }
    }
}
