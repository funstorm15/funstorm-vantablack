import QtQuick
import QtQuick.Window
import org.kde.kirigami as Kirigami
import Linpixel
import ".."

// A monochrome theme icon painted in `color`. Breeze files are tinted by a small shader, because
// Kirigami.Icon drops dark tints on file icons under the Plasma platform theme (a black icon on a
// white tile came out white). `mask: false` shows the icon in its own colors.
Item {
    id: root
    property string name
    property real size: 16 * Theme.s
    property bool mask: true
    property color color: Theme.text
    readonly property string file: mask ? Shell.glyph(name) : ""
    readonly property bool tinted: file.indexOf("file:") === 0 || file.indexOf("qrc:") === 0

    width: size
    height: size
    implicitWidth: size
    implicitHeight: size

    Image {
        id: img
        anchors.fill: parent
        visible: false
        source: root.tinted ? root.file : ""
        sourceSize: Qt.size(Math.ceil(root.width * Screen.devicePixelRatio), Math.ceil(root.height * Screen.devicePixelRatio))
        fillMode: Image.PreserveAspectFit
        smooth: true
    }
    ShaderEffect {
        anchors.fill: parent
        visible: root.tinted && img.status === Image.Ready
        property var source: img
        property color tint: root.color
        fragmentShader: "qrc:/qml/shaders/tint.frag.qsb"
    }
    // Names Breeze has no file for, and full-color icons.
    Kirigami.Icon {
        anchors.fill: parent
        visible: !root.tinted && root.name !== ""
        source: visible ? (root.mask ? root.file : root.name) : ""
        isMask: root.mask
        color: root.color
    }
}
