import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import Linpixel

Kirigami.FormLayout {
    CheckBox { Kirigami.FormData.label: "History:"; text: "Keep a clipboard history"; checked: Config.clipboardEnabled; onToggled: Config.clipboardEnabled = checked }
    SpinBox { Kirigami.FormData.label: "Items to keep:"; from: 10; to: 500; stepSize: 10; value: Config.clipboardMax; onValueModified: Config.clipboardMax = value }
    CheckBox { Kirigami.FormData.label: "Privacy:"; text: "Save history to disk (otherwise only pinned items survive a restart)"; checked: Config.clipboardPersist; onToggled: Config.clipboardPersist = checked }
    Label { text: "Entries that password managers mark as secret are never recorded."; opacity: 0.7 }
    Button { Kirigami.FormData.label: "Data:"; text: "Clear history (keeps pinned)"; icon.name: "edit-clear-history"; onClicked: Clipboard.clear() }
    Label { Kirigami.FormData.label: "Shortcut:"; text: "Ctrl+Alt+V opens the clipboard with the search box focused. Enter copies the first match." }
}
