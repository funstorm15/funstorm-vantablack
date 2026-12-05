import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Linpixel
import "components"
import "tabs"

// The open notch: a tab strip and settings on top, the active tab below.
// Every tab is built lazily on first visit and kept, so switching back is instant.
Item {
    id: root
    signal closeRequested()

    RowLayout {
        id: header
        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: Theme.pad; rightMargin: Theme.pad - 5 * Theme.s; topMargin: Math.round(6 * Theme.s) }
        height: Math.round(34 * Theme.s)
        spacing: 0

        // Tabs: a flat row of thin icons, no container. The current one is brighter and has a
        // small dot under it that glides between tabs.
        Item {
            Layout.preferredHeight: Math.round(34 * Theme.s)
            Layout.preferredWidth: tabRow.implicitWidth
            // On glass, a frosted capsule keeps the icons legible over the refracting rim.
            Rectangle {
                visible: Theme.blur
                anchors { fill: parent; leftMargin: -5 * Theme.s; rightMargin: -5 * Theme.s }
                radius: height / 2
                color: Theme.chip
                Frost {}
            }
            Row {
                id: tabRow
                anchors.verticalCenter: parent.verticalCenter
                spacing: 0
                Repeater {
                    id: tabRepeater
                    model: Notch.tabs
                    Item {
                        width: Math.round(36 * Theme.s); height: Math.round(32 * Theme.s)
                        readonly property bool active: Notch.tab === modelData
                        readonly property int badge: modelData === "notifications" ? Notifications.unread
                                                   : modelData === "agents" ? Agents.waiting
                                                   : modelData === "files" ? Shelf.count : 0
                        IconGlyph {
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: -2 * Theme.s
                            name: Notch.tabInfo[modelData].icon
                            size: 17 * Theme.s
                            color: parent.active ? Theme.text : tabMouse.containsMouse ? Theme.dim : Theme.faint
                            Behavior on color { ColorAnimation { duration: Theme.dur(140) } }
                        }
                        Rectangle {
                            visible: parent.badge > 0 && modelData !== "files"
                            width: Math.max(13 * Theme.s, badgeText.implicitWidth + 6 * Theme.s); height: 13 * Theme.s; radius: height / 2
                            x: parent.width / 2 + 3 * Theme.s; y: 1 * Theme.s
                            color: modelData === "agents" ? Theme.warning : Theme.danger
                            Text { id: badgeText; anchors.centerIn: parent; text: parent.parent.badge > 99 ? "99+" : parent.parent.badge; color: "white"; font.pixelSize: 8.5 * Theme.s; font.weight: Font.Bold }
                        }
                        MouseArea {
                            id: tabMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Notch.tab = modelData
                        }
                        Accessible.role: Accessible.PageTab
                        Accessible.name: Notch.tabInfo[modelData].title
                        ToolTip.visible: tabMouse.containsMouse
                        ToolTip.delay: 700
                        ToolTip.text: Notch.tabInfo[modelData].title
                    }
                }
            }
            Rectangle {
                id: indicator
                property Item target: tabRepeater.count > 0 ? tabRepeater.itemAt(Math.max(0, Notch.tabs.indexOf(Notch.tab))) : null
                width: 4 * Theme.s; height: width; radius: width / 2
                x: target ? tabRow.x + target.x + (target.width - width) / 2 : 0
                y: tabRow.y + tabRow.height - 4 * Theme.s
                color: Theme.accent
                Behavior on x { enabled: Theme.motion; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            }
        }

        Item { Layout.fillWidth: true }

        // Settings: faint until hovered.
        Item {
            Layout.preferredHeight: Math.round(34 * Theme.s)
            Layout.preferredWidth: Math.round(34 * Theme.s)
            Rectangle {
                visible: Theme.blur
                anchors.fill: parent
                radius: height / 2
                color: Theme.chip
                Frost {}
            }
            Row {
                id: actions
                anchors.centerIn: parent
                IconButton { icon: "configure"; tip: "Settings"; color: hovered ? Theme.text : Theme.dim; size: 28 * Theme.s; iconSize: 15 * Theme.s; onClicked: Notch.settings(Notch.tab) }
            }
        }
    }

    Item {
        id: body
        anchors { left: parent.left; right: parent.right; top: header.bottom; bottom: parent.bottom; topMargin: Math.round(8 * Theme.s); leftMargin: Theme.pad; rightMargin: Theme.pad; bottomMargin: Theme.pad }

        Repeater {
            model: Notch.allTabs
            Loader {
                id: tabLoader
                anchors.fill: parent
                readonly property bool current: Notch.tab === modelData
                property bool visited: false
                onCurrentChanged: if (current) visited = true
                Component.onCompleted: visited = current
                active: visited
                visible: current
                opacity: current ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.dur(160) } }
                source: "tabs/" + modelData.charAt(0).toUpperCase() + modelData.slice(1) + "Tab.qml"
            }
        }
    }

    Connections {
        target: Notch
        function onExpandedChanged() { if (Notch.expanded && Notch.tab === "notifications") markRead.restart() }
        function onTabChanged() { if (Notch.expanded && Notch.tab === "notifications") markRead.restart() }
    }
    Timer { id: markRead; interval: 1500; onTriggered: if (Notch.expanded && Notch.tab === "notifications") Notifications.markAllRead() }
}
