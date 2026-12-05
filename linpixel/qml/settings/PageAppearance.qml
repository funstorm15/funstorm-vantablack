import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import Linpixel
import ".."

Kirigami.FormLayout {
    GridLayout {
        Kirigami.FormData.label: "Surface:"
        columns: 4
        columnSpacing: 10
        rowSpacing: 10
        Repeater {
            model: Theme.names
            ColumnLayout {
                spacing: 4
                readonly property var pal: Theme.palettes[modelData]
                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    width: 74; height: 40; radius: 20
                    color: pal.surface
                    border.width: Config.theme === modelData ? 3 : 1
                    border.color: Config.theme === modelData ? Kirigami.Theme.highlightColor : Qt.rgba(0.5, 0.5, 0.5, 0.4)
                    Rectangle { width: 26; height: 8; radius: 4; color: pal.accent; anchors.centerIn: parent }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Config.theme = modelData }
                }
                Label { Layout.alignment: Qt.AlignHCenter; text: pal.label; font.pointSize: Kirigami.Theme.smallFont.pointSize }
            }
        }
    }
    ComboBox {
        Kirigami.FormData.label: "Shape:"
        model: ["Notch (joined to the top edge)", "Island (floating)"]
        currentIndex: Config.shape === "island" ? 1 : 0
        onActivated: (i) => Config.shape = i === 1 ? "island" : "notch"
    }
    CheckBox { Kirigami.FormData.label: "Effects:"; text: "Blur behind glass surfaces"; checked: Config.blur; onToggled: Config.blur = checked }
    CheckBox { text: "Tint with the album artwork color"; checked: Config.albumTint; onToggled: Config.albumTint = checked }
    CheckBox { text: "Reduce motion (no springs or fades)"; checked: Config.reduceMotion; onToggled: Config.reduceMotion = checked }
    RowLayout {
        Kirigami.FormData.label: "Accent:"
        Repeater {
            model: ["", "#7aa2ff", "#4ade80", "#fbbf24", "#f87171", "#c38bff", "#ff7ad9", "#22d3ee", "#ffffff"]
            Rectangle {
                width: 26; height: 26; radius: 13
                color: modelData === "" ? "transparent" : modelData
                border.width: Config.accent === modelData ? 3 : 1
                border.color: Config.accent === modelData ? Kirigami.Theme.highlightColor : Qt.rgba(0.5, 0.5, 0.5, 0.5)
                Label { visible: modelData === ""; anchors.centerIn: parent; text: "A"; font.bold: true }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Config.accent = modelData }
                ToolTip.visible: modelData === "" && hov.hovered
                ToolTip.text: "Automatic (theme or album color)"
                HoverHandler { id: hov }
            }
        }
    }
    RowLayout {
        Kirigami.FormData.label: "Size:"
        Slider { from: 0.8; to: 1.3; stepSize: 0.05; value: Config.scale; onMoved: Config.scale = Math.round(value * 100) / 100; Layout.preferredWidth: 200 }
        Label { text: Math.round(Config.scale * 100) + "%" }
    }
}
