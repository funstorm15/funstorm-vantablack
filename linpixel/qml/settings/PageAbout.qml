import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import Linpixel

ColumnLayout {
    spacing: 12
    Item { Layout.preferredHeight: 20 }
    Image { Layout.alignment: Qt.AlignHCenter; source: "qrc:/assets/linpixel.svg"; sourceSize: Qt.size(72, 72) }
    Label { Layout.alignment: Qt.AlignHCenter; text: "linPixel " + Shell.version; font.pointSize: Kirigami.Theme.defaultFont.pointSize + 6; font.bold: true }
    Label { Layout.alignment: Qt.AlignHCenter; text: "A dynamic notch for KDE Plasma."; opacity: 0.8 }
    Label {
        Layout.alignment: Qt.AlignHCenter
        Layout.maximumWidth: 480
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        opacity: 0.7
        text: "Inspired by OpenPixel (justnightt) and QNotch (Soma Somorjai). Local first: settings live in ~/.config/linpixel, data in ~/.local/share/linpixel. No accounts, no telemetry."
    }
    RowLayout {
        Layout.alignment: Qt.AlignHCenter
        Button { text: "Quit linPixel"; icon.name: "application-exit"; onClicked: Shell.quit() }
    }
}
