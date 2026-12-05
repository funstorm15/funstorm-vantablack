import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import Linpixel
import ".."

ColumnLayout {
    spacing: 8
    Kirigami.FormLayout { Layout.fillWidth: true; Item { Kirigami.FormData.isSection: true; Kirigami.FormData.label: "Tabs in the panel" } }
    Label { Layout.leftMargin: 24; text: "Turn tabs on or off and change their order. Turned-off tabs are never built."; opacity: 0.75 }
    Repeater {
        model: {
            var on = Config.tabs.slice()
            return on.concat(Notch.allTabs.filter(t => on.indexOf(t) < 0))
        }
        RowLayout {
            Layout.leftMargin: 24
            Layout.rightMargin: 24
            readonly property bool enabledTab: Config.tabs.indexOf(modelData) >= 0
            CheckBox {
                checked: parent.enabledTab
                enabled: !(parent.enabledTab && Config.tabs.length === 1)
                onToggled: {
                    var t = Config.tabs.slice()
                    if (checked) t.push(modelData); else t.splice(t.indexOf(modelData), 1)
                    Config.tabs = t
                }
            }
            Kirigami.Icon { source: Shell.glyph(Notch.tabInfo[modelData].icon); isMask: true; color: Kirigami.Theme.textColor; Layout.preferredWidth: 20; Layout.preferredHeight: 20 }
            Label { text: Notch.tabInfo[modelData].title; Layout.fillWidth: true; opacity: parent.enabledTab ? 1 : 0.5 }
            ToolButton {
                icon.name: "go-up"; enabled: parent.enabledTab && Config.tabs.indexOf(modelData) > 0
                onClicked: { var t = Config.tabs.slice(); var i = t.indexOf(modelData); t.splice(i, 1); t.splice(i - 1, 0, modelData); Config.tabs = t }
            }
            ToolButton {
                icon.name: "go-down"; enabled: parent.enabledTab && Config.tabs.indexOf(modelData) < Config.tabs.length - 1
                onClicked: { var t = Config.tabs.slice(); var i = t.indexOf(modelData); t.splice(i, 1); t.splice(i + 1, 0, modelData); Config.tabs = t }
            }
        }
    }
}
