import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import Linpixel

Kirigami.FormLayout {
    CheckBox { Kirigami.FormData.label: "Startup:"; text: "Start linPixel when I log in"; checked: Config.autostart; onToggled: Config.autostart = checked }
    Item { Kirigami.FormData.isSection: true }
    ComboBox {
        Kirigami.FormData.label: "Display:"
        model: ["Primary display"].concat(Shell.screens)
        currentIndex: Config.screen === "" ? 0 : Math.max(0, Shell.screens.indexOf(Config.screen) + 1)
        onActivated: (i) => Config.screen = i === 0 ? "" : Shell.screens[i - 1]
    }
    ComboBox {
        Kirigami.FormData.label: "Open the panel:"
        model: ["When I hover the notch", "When I click the notch"]
        currentIndex: Config.openOn === "click" ? 1 : 0
        onActivated: (i) => Config.openOn = i === 1 ? "click" : "hover"
    }
    RowLayout {
        Kirigami.FormData.label: "Hover delay:"
        enabled: Config.openOn === "hover"
        Slider { from: 0; to: 600; stepSize: 20; value: Config.hoverDelay; onMoved: Config.hoverDelay = value; Layout.preferredWidth: 200 }
        Label { text: Config.hoverDelay + " ms" }
    }
    RowLayout {
        Kirigami.FormData.label: "Close after leaving:"
        Slider { from: 100; to: 2000; stepSize: 50; value: Config.leaveDelay; onMoved: Config.leaveDelay = value; Layout.preferredWidth: 200 }
        Label { text: Config.leaveDelay + " ms" }
    }
    CheckBox { text: "Reopen on the last tab"; checked: Config.reopenLastTab; onToggled: Config.reopenLastTab = checked }
    CheckBox { text: "Keep the panel pinned open"; checked: Config.pinned; onToggled: Config.pinned = checked }
    Item { Kirigami.FormData.isSection: true }
    ComboBox {
        Kirigami.FormData.label: "Fullscreen apps:"
        model: ["Turn the notch into frosted glass", "Hide the notch", "Keep it as it is"]
        currentIndex: Config.fullscreenMode === "hide" ? 1 : Config.fullscreenMode === "normal" ? 2 : 0
        onActivated: (i) => Config.fullscreenMode = ["glass", "hide", "normal"][i]
    }
    Label {
        visible: Shell.fullscreenActive
        text: "Fullscreen now: " + Shell.activeApp
        opacity: 0.7
    }
    Item { Kirigami.FormData.isSection: true }
    RowLayout {
        Kirigami.FormData.label: "Reset:"
        Button { text: "Restore default settings"; icon.name: "edit-undo"; onClicked: Config.resetAll() }
        Button { text: "Restart linPixel"; icon.name: "view-refresh"; onClicked: Shell.restart() }
    }
}
