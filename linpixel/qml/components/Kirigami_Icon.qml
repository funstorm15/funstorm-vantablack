import QtQuick
import org.kde.kirigami as Kirigami
import Linpixel
import ".."

// Theme icon by name or file path. Symbolic icons are tinted; colorful app icons keep their colors.
Item {
    id: root
    property string name
    property color tint: Theme.text
    readonly property bool isMask: name.indexOf("/") !== 0 && (name.indexOf("dialog-") === 0 || name.indexOf("-symbolic") > 0 || name === "chronometer"
                                         || name === "preferences-desktop-notification-bell" || name === "notifications" || name === "kdeconnect"
                                         || ["bell","info","check","warning","error","chat","code","link","clock","download","bolt","build"].indexOf(name) >= 0)
    IconGlyph {
        anchors.fill: parent
        visible: root.isMask
        name: root.isMask ? root.name : ""
        color: root.tint
    }
    Kirigami.Icon {
        anchors.fill: parent
        visible: !root.isMask
        source: visible ? (root.name.indexOf("/") === 0 ? "file://" + root.name : root.name) : ""
    }
}
