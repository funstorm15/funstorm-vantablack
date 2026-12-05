import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import Linpixel

Kirigami.FormLayout {
    Label { Kirigami.FormData.label: "Toggle panel:"; text: "Ctrl+Alt+N" }
    Label { Kirigami.FormData.label: "Clipboard:"; text: "Ctrl+Alt+V" }
    Label { Kirigami.FormData.label: "Files, Agents, Lyrics:"; text: "Unassigned" }
    Label { Kirigami.FormData.label: "Close panel:"; text: "Esc" }
    Button {
        Kirigami.FormData.label: "Change:"
        text: "Open System Settings, Shortcuts"
        icon.name: "preferences-desktop-keyboard"
        onClicked: Shell.runDetached("systemsettings", ["kcm_keys"])
    }
    Label { text: "linPixel's shortcuts are listed there under \"linPixel\"."; opacity: 0.7 }
    Item { Kirigami.FormData.isSection: true; Kirigami.FormData.label: "Command line" }
    TextArea {
        Layout.preferredWidth: 460
        readOnly: true
        font.family: "monospace"
        text: "linpixel toggle [home|media|clipboard|files|agents|notifications]\nlinpixel settings\nlinpixel notify TITLE [BODY] [--level success]\nlinpixel quit"
    }
}
