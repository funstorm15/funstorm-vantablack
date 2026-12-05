import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import Linpixel
import ".."

// A regular Plasma window (native look) with one page per area.
ApplicationWindow {
    id: w
    width: 860
    height: 600
    minimumWidth: 720
    minimumHeight: 480
    visible: true
    title: "linPixel Settings"

    property string page: "general"
    function showPage(p) {
        var map = { home: "general", files: "general", clipboard: "clipboard", media: "media", agents: "agents", notifications: "notifications", weather: "weather" }
        page = map[p] || (pages.some(x => x.id === p) ? p : "general")
        w.raise(); w.requestActivate()
    }
    readonly property var pages: [
        { id: "general", title: "General", icon: "configure" },
        { id: "appearance", title: "Appearance", icon: "preferences-desktop-theme" },
        { id: "notch", title: "Notch & peeks", icon: "preferences-desktop-notification-bell" },
        { id: "tabs", title: "Tabs", icon: "view-list-icons" },
        { id: "media", title: "Media", icon: "view-media-track" },
        { id: "clipboard", title: "Clipboard", icon: "edit-paste" },
        { id: "notifications", title: "Notifications", icon: "notifications" },
        { id: "agents", title: "Claude Code", icon: "utilities-terminal-symbolic" },
        { id: "weather", title: "Weather", icon: "weather-few-clouds" },
        { id: "shortcuts", title: "Shortcuts", icon: "preferences-desktop-keyboard" },
        { id: "about", title: "About", icon: "help-about" }
    ]

    RowLayout {
        anchors.fill: parent
        spacing: 0

        Rectangle {
            Layout.fillHeight: true
            Layout.preferredWidth: 210
            color: Kirigami.Theme.alternateBackgroundColor
            ListView {
                id: nav
                anchors { fill: parent; margins: 8 }
                model: w.pages
                spacing: 2
                header: RowLayout {
                    width: nav.width
                    height: 56
                    spacing: 10
                    Image { source: "qrc:/assets/linpixel.svg"; sourceSize: Qt.size(28, 28); Layout.leftMargin: 8 }
                    ColumnLayout {
                        spacing: 0
                        Label { text: "linPixel"; font.bold: true; font.pointSize: Kirigami.Theme.defaultFont.pointSize + 2 }
                        Label { text: "v" + Shell.version; opacity: 0.6; font.pointSize: Kirigami.Theme.smallFont.pointSize }
                    }
                }
                delegate: ItemDelegate {
                    width: nav.width
                    text: modelData.title
                    icon.source: Shell.glyph(modelData.icon)
                    icon.color: Kirigami.Theme.textColor
                    highlighted: w.page === modelData.id
                    onClicked: w.page = modelData.id
                }
            }
        }
        Kirigami.Separator { Layout.fillHeight: true }

        ScrollView {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth
            clip: true
            Loader {
                width: scroll.availableWidth
                source: "Page" + w.page.charAt(0).toUpperCase() + w.page.slice(1) + ".qml"
            }
        }
    }
}
