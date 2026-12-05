import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Linpixel
import "../components"
import ".."

// Claude Code: usage limits on top, live sessions below.
ColumnLayout {
    id: root
    spacing: 10 * Theme.s

    property double now: Date.now()
    Timer { interval: 30000; repeat: true; running: Notch.expanded && Notch.tab === "agents"; onTriggered: root.now = Date.now() }
    Connections {
        target: Notch
        function onTabChanged() { if (Notch.tab === "agents" && Notch.expanded) { Agents.refreshUsage(false); root.now = Date.now() } }
    }

    function resetText(ms) {
        if (!ms) return ""
        var d = (ms - now) / 60000
        if (d <= 0) return "resets now"
        if (d < 60) return "resets in " + Math.round(d) + "m"
        if (d < 48 * 60) return "resets in " + Math.floor(d / 60) + "h " + Math.round(d % 60) + "m"
        return "resets " + Qt.formatDateTime(new Date(ms), "ddd h:mm")
    }
    function since(ms) {
        var m = Math.round((now - ms) / 60000)
        return m < 1 ? "just now" : m < 60 ? m + "m" : Math.floor(m / 60) + "h " + (m % 60) + "m"
    }

    // ---- usage
    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: usageCol.implicitHeight + 2 * 12 * Theme.s
        radius: Theme.radiusCard
        color: Theme.card
        border.color: Theme.stroke
        visible: Agents.claudeInstalled
        ColumnLayout {
            id: usageCol
            anchors { fill: parent; margins: 12 * Theme.s; leftMargin: 14 * Theme.s; rightMargin: 10 * Theme.s }
            spacing: 6 * Theme.s
            RowLayout {
                Layout.fillWidth: true
                Text { text: "Claude usage" + (Agents.usagePlan ? " · " + Agents.usagePlan : ""); color: Theme.dim; font.pixelSize: Theme.fontSmall; font.weight: Font.DemiBold }
                Item { Layout.fillWidth: true }
                Text { visible: Agents.usageCheckedAt > 0; text: "updated " + Theme.timeAgo(Agents.usageCheckedAt) + (Theme.timeAgo(Agents.usageCheckedAt) === "now" ? "" : " ago"); color: Theme.faint; font.pixelSize: Theme.fontSmall }
                IconButton { icon: "view-refresh"; tip: "Refresh"; size: 24 * Theme.s; iconSize: 12 * Theme.s; onClicked: Agents.refreshUsage(true) }
            }
            Text {
                visible: Agents.usageState !== "ok"
                text: Agents.usageState === "loading" ? "Loading…" : Agents.usageMessage || "Unavailable"
                color: Agents.usageState === "unavailable" ? Theme.warning : Theme.faint
                font.pixelSize: Theme.fontBody
            }
            GridLayout {
                Layout.fillWidth: true
                visible: Agents.usageState === "ok" || Agents.usage.length > 0
                columns: 2
                columnSpacing: 18 * Theme.s
                rowSpacing: 6 * Theme.s
                Repeater {
                    model: Agents.usage
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        spacing: 3 * Theme.s
                        RowLayout {
                            Layout.fillWidth: true
                            Text { text: modelData.label; color: Theme.text; font.pixelSize: Theme.fontSmall + 1; font.weight: Font.Medium }
                            Item { Layout.fillWidth: true }
                            Text { text: Math.round(modelData.percent) + "%"; color: modelData.percent >= 90 ? Theme.danger : modelData.percent >= 70 ? Theme.warning : Theme.text; font.pixelSize: Theme.fontSmall + 1; font.weight: Font.DemiBold; font.family: Theme.mono; font.features: { "tnum": 1 } }
                        }
                        SlimSlider { Layout.fillWidth: true; implicitHeight: 6 * Theme.s; interactive: false; value: modelData.percent / 100
                                     fillColor: modelData.percent >= 90 ? Theme.danger : modelData.percent >= 70 ? Theme.warning : Theme.accent }
                        Text { text: root.resetText(modelData.resets); color: Theme.faint; font.pixelSize: Theme.fontSmall }
                    }
                }
            }
        }
    }

    // ---- sessions
    Placeholder {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: Agents.sessions.length === 0
        icon: "utilities-terminal-symbolic"
        showIcon: !Agents.claudeInstalled
        title: !Agents.claudeInstalled ? "Claude Code not found" : Agents.hooksInstalled ? "No sessions running" : "Connect Claude Code"
        message: !Agents.claudeInstalled ? "Install Claude Code to see your sessions here."
               : Agents.hooksInstalled ? "Start claude in a terminal. Each session shows up here, and the notch tells you when one needs you."
               : "Adds a small hook to ~/.claude/settings.json (a backup is kept)."
        actionText: Agents.claudeInstalled && !Agents.hooksInstalled ? "Connect" : ""
        onAction: Agents.installHooks(Shell.executable)
    }

    ListView {
        id: list
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: Agents.sessions.length > 0
        clip: true
        spacing: 6 * Theme.s
        model: Agents.sessions
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        header: RowLayout {
            width: list.width
            height: 24 * Theme.s
            Text { text: Agents.working + " working" + (Agents.waiting ? " · " + Agents.waiting + " waiting for you" : ""); color: Theme.dim; font.pixelSize: Theme.fontSmall }
            Item { Layout.fillWidth: true }
            Text {
                text: "Clear finished"
                visible: Agents.sessions.some(s => s.status === "done" || s.status === "idle")
                color: Theme.accent; font.pixelSize: Theme.fontSmall
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Agents.clearDone() }
            }
        }
        delegate: Rectangle {
            id: row
            required property var modelData
            readonly property color statusColor: modelData.status === "waiting" ? Theme.warning : modelData.status === "working" ? Theme.accent : modelData.status === "done" ? Theme.success : Theme.faint
            width: list.width - 8 * Theme.s
            height: 58 * Theme.s
            radius: 12 * Theme.s
            color: mouse.containsMouse ? Theme.cardHover : Theme.card
            MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: row.modelData.canFocus ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: if (row.modelData.canFocus) { Agents.focus(row.modelData.id); Notch.close() } }
            Rectangle {
                id: icon
                width: 34 * Theme.s; height: width; radius: 10 * Theme.s
                anchors { left: parent.left; leftMargin: 10 * Theme.s; verticalCenter: parent.verticalCenter }
                color: Theme.alpha(row.statusColor, 0.16)
                IconGlyph {
                    anchors.centerIn: parent
                    size: 16 * Theme.s
                    color: row.statusColor
                    name: row.modelData.status === "waiting" ? "dialog-warning" : row.modelData.status === "done" ? "dialog-ok" : "utilities-terminal-symbolic"
                    RotationAnimation on rotation { running: false }
                }
            }
            Column {
                anchors { left: icon.right; leftMargin: 10 * Theme.s; right: actions.left; rightMargin: 8 * Theme.s; verticalCenter: parent.verticalCenter }
                spacing: 2 * Theme.s
                Text { width: parent.width; text: row.modelData.title || "Claude session"; elide: Text.ElideRight; color: Theme.text; font.pixelSize: Theme.fontBody; font.weight: Font.DemiBold }
                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    font.pixelSize: Theme.fontSmall + 1
                    color: row.modelData.status === "waiting" ? Theme.warning : Theme.dim
                    text: {
                        var parts = []
                        if (row.modelData.project && row.modelData.project !== row.modelData.title) parts.push(row.modelData.project)
                        var st = row.modelData.status
                        if (st === "waiting") parts.push(row.modelData.message || "Needs you")
                        else if (st === "working") parts.push((row.modelData.tool ? row.modelData.tool + " · " : "") + "working for " + root.since(row.modelData.since))
                        else if (st === "done") parts.push("Done " + root.since(row.modelData.since) + (root.since(row.modelData.since) === "just now" ? "" : " ago"))
                        else parts.push("Ready")
                        return parts.join(" · ")
                    }
                }
            }
            Row {
                id: actions
                anchors { right: parent.right; rightMargin: 8 * Theme.s; verticalCenter: parent.verticalCenter }
                spacing: 2 * Theme.s
                IconButton { visible: row.modelData.canFocus; icon: "window-new"; tip: "Show the terminal"; onClicked: { Agents.focus(row.modelData.id); Notch.close() } }
                IconButton { visible: mouse.containsMouse || hovered; icon: "window-close"; tip: "Forget"; onClicked: Agents.forget(row.modelData.id) }
            }
        }
    }
}
