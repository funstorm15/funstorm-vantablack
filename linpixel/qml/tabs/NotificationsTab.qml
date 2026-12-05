import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Linpixel
import "../components"
import ".."

ColumnLayout {
    id: root
    spacing: 8 * Theme.s

    RowLayout {
        Layout.fillWidth: true
        visible: Notifications.items.length > 0
        Text { text: Notifications.items.length + (Notifications.items.length === 1 ? " notification" : " notifications"); color: Theme.dim; font.pixelSize: Theme.fontBody }
        Item { Layout.fillWidth: true }
        PillButton { text: "Clear all"; icon: "edit-clear-all"; onClicked: Notifications.clear() }
    }

    Placeholder {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: Notifications.items.length === 0
        icon: "notifications"
        title: "No notifications"
        message: "Desktop notifications" + (Config.mirrorDesktopNotifications ? "" : " (off in Settings)") + " and anything your scripts send with `linpixel notify` land here."
    }

    ListView {
        id: list
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: Notifications.items.length > 0
        clip: true
        spacing: 6 * Theme.s
        model: Notifications.items
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        delegate: Rectangle {
            id: row
            required property var modelData
            readonly property color levelColor: modelData.level === "error" ? Theme.danger : modelData.level === "warning" ? Theme.warning : modelData.level === "success" ? Theme.success : Theme.accent
            width: list.width - 8 * Theme.s
            height: Math.max(54 * Theme.s, col.implicitHeight + 20 * Theme.s)
            radius: 12 * Theme.s
            color: mouse.containsMouse ? Theme.cardHover : Theme.card
            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: row.modelData.defaultAction ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: if (row.modelData.defaultAction) { Notifications.invoke(row.modelData.id, row.modelData.defaultAction); Notch.close() }
            }
            Rectangle {
                visible: !row.modelData.read
                width: 6 * Theme.s; height: width; radius: width / 2
                color: row.levelColor
                anchors { left: parent.left; leftMargin: 4 * Theme.s; verticalCenter: parent.verticalCenter }
            }
            Rectangle {
                id: badge
                width: 32 * Theme.s; height: width; radius: 10 * Theme.s
                anchors { left: parent.left; leftMargin: 14 * Theme.s; top: parent.top; topMargin: 10 * Theme.s }
                color: Theme.alpha(row.levelColor, 0.14)
                Kirigami_Icon { anchors.centerIn: parent; width: 18 * Theme.s; height: width; name: row.modelData.icon || "preferences-desktop-notification-bell"; tint: row.levelColor }
            }
            ColumnLayout {
                id: col
                anchors { left: badge.right; leftMargin: 10 * Theme.s; right: actions.left; rightMargin: 8 * Theme.s; top: parent.top; topMargin: 10 * Theme.s }
                spacing: 2 * Theme.s
                RowLayout {
                    Layout.fillWidth: true
                    Text { Layout.fillWidth: true; text: row.modelData.title; elide: Text.ElideRight; color: Theme.text; font.pixelSize: Theme.fontBody; font.weight: Font.DemiBold; textFormat: Text.PlainText }
                    Text { text: (row.modelData.app ? row.modelData.app + " · " : "") + Theme.timeAgo(row.modelData.time); color: Theme.faint; font.pixelSize: Theme.fontSmall }
                }
                Text { Layout.fillWidth: true; visible: text !== ""; text: row.modelData.body || ""; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight; color: Theme.dim; font.pixelSize: Theme.fontSmall + 1; textFormat: Text.PlainText }
                Flow {
                    Layout.fillWidth: true
                    visible: !!row.modelData.actions && row.modelData.actions.length > 0
                    spacing: 4 * Theme.s
                    Repeater {
                        model: row.modelData.actions || []
                        Chip {
                            text: modelData.label || "Open"
                            visible: !!modelData.url || (!!modelData.id && Notifications.mode === "server")
                            onClicked: {
                                if (modelData.url) { Shell.openUrl(modelData.url); Notch.close() }
                                else Notifications.invoke(row.modelData.id, modelData.id)
                            }
                        }
                    }
                }
                Item { Layout.preferredHeight: 2 }
            }
            Row {
                id: actions
                anchors { right: parent.right; rightMargin: 6 * Theme.s; top: parent.top; topMargin: 8 * Theme.s }
                visible: mouse.containsMouse || muteBtn.hovered || closeBtn.hovered
                IconButton { id: muteBtn; visible: !!row.modelData.app; icon: "notifications-disabled"; tip: "Mute " + row.modelData.app; onClicked: Notifications.muteApp(row.modelData.app) }
                IconButton { id: closeBtn; icon: "window-close"; tip: "Dismiss"; onClicked: Notifications.dismiss(row.modelData.id) }
            }
        }
    }
}
