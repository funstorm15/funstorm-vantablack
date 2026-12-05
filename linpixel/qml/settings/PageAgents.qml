import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import Linpixel

Kirigami.FormLayout {
    RowLayout {
        Kirigami.FormData.label: "Claude Code:"
        Kirigami.Icon { source: Agents.hooksInstalled ? "dialog-ok" : "dialog-information"; Layout.preferredWidth: 18; Layout.preferredHeight: 18 }
        Label { text: !Agents.claudeInstalled ? "Not installed" : Agents.hooksInstalled ? "Connected" : "Not connected" }
    }
    RowLayout {
        visible: Agents.claudeInstalled
        Button { visible: !Agents.hooksInstalled; text: "Connect"; icon.name: "network-connect"; highlighted: true; onClicked: Agents.installHooks(Shell.executable) }
        Button { visible: Agents.hooksInstalled; text: "Reconnect"; icon.name: "view-refresh"; onClicked: Agents.installHooks(Shell.executable) }
        Button { visible: Agents.hooksInstalled; text: "Disconnect"; icon.name: "network-disconnect"; onClicked: Agents.removeHooks() }
    }
    Label {
        text: "Adds hooks to ~/.claude/settings.json that run \"" + Shell.executable + " agent\" on session events. A backup is saved as settings.json.linpixel-backup. New sessions pick it up; restart running ones."
        wrapMode: Text.Wrap; Layout.maximumWidth: 460; opacity: 0.75
    }
    Item { Kirigami.FormData.isSection: true }
    CheckBox { Kirigami.FormData.label: "Alerts:"; text: "Play a sound when Claude needs me or finishes"; checked: Config.agentSounds; onToggled: Config.agentSounds = checked }
    SpinBox { Kirigami.FormData.label: "Refresh usage every:"; from: 2; to: 60; value: Config.usageRefreshMin; onValueModified: Config.usageRefreshMin = value; textFromValue: (v) => v + " min" }
    Label { text: "Usage limits are read with your local Claude Code sign-in and sent only to api.anthropic.com."; wrapMode: Text.Wrap; Layout.maximumWidth: 460; opacity: 0.7 }
}
