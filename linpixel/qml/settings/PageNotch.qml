import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import Linpixel

Kirigami.FormLayout {
    ComboBox {
        Kirigami.FormData.label: "Collapsed notch:"
        model: ["Clock & live status", "Clock only", "Clock and system stats", "Nothing"]
        currentIndex: Config.pillContent === "clock" ? 1 : Config.pillContent === "stats" ? 2 : Config.pillContent === "none" ? 3 : 0
        onActivated: (i) => Config.pillContent = ["status", "clock", "stats", "none"][i]
    }
    CheckBox { Kirigami.FormData.label: "While music plays:"; text: "Show a small visualizer"; checked: Config.showVisualizer; onToggled: Config.showVisualizer = checked }
    CheckBox { text: "Show the current lyric line in the pill"; checked: Config.showLyricsInPill; onToggled: Config.showLyricsInPill = checked }
    Item { Kirigami.FormData.isSection: true; Kirigami.FormData.label: "System" }
    CheckBox {
        Kirigami.FormData.label: "While linPixel runs:"
        text: "Show Plasma's on-screen popups (volume, brightness, keyboard layout…) in the notch and mute system event sounds"
        checked: Config.quietSystem; onToggled: Config.quietSystem = checked
    }
    Label { text: "Everything is restored when linPixel quits."; opacity: 0.7 }
    Item { Kirigami.FormData.isSection: true; Kirigami.FormData.label: "Peeks" }
    Label { text: "A peek briefly widens the notch to show something, without opening the panel."; wrapMode: Text.Wrap; Layout.maximumWidth: 420; opacity: 0.75 }
    CheckBox { Kirigami.FormData.label: "Peek for:"; text: "Notifications"; checked: Config.peekNotifications; onToggled: Config.peekNotifications = checked }
    CheckBox { text: "Volume changes"; checked: Config.peekVolume; onToggled: Config.peekVolume = checked }
    CheckBox { text: "New track"; checked: Config.peekTrack; onToggled: Config.peekTrack = checked }
    CheckBox { text: "Claude Code needs me or finished"; checked: Config.peekAgents; onToggled: Config.peekAgents = checked }
    RowLayout {
        Kirigami.FormData.label: "Peek duration:"
        Slider { from: 2; to: 10; stepSize: 1; value: Config.peekSeconds; onMoved: Config.peekSeconds = value; Layout.preferredWidth: 200 }
        Label { text: Config.peekSeconds + " s" }
    }
    Label { text: "Tip: scroll on the notch to change the volume."; opacity: 0.7 }
}
