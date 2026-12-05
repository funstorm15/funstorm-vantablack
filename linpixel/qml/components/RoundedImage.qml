import QtQuick
import QtQuick.Effects
import Linpixel
import ".."

// Image clipped to a rounded rectangle; shows `fallbackIcon` while there is no image.
Item {
    id: root
    property alias source: img.source
    property real radius: 8
    property string fallbackIcon: "media-album-cover"
    property alias status: img.status
    property int fillMode: Image.PreserveAspectCrop

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: Theme.card
        visible: img.status !== Image.Ready
        readonly property bool appIcon: root.fallbackIcon !== "" && Shell.glyph(root.fallbackIcon) === root.fallbackIcon && Shell.hasIcon(root.fallbackIcon)
        IconGlyph {
            anchors.centerIn: parent
            name: parent.appIcon ? root.fallbackIcon : (Shell.glyph(root.fallbackIcon) !== root.fallbackIcon ? root.fallbackIcon : "view-media-track")
            mask: !parent.appIcon
            size: Math.min(parent.width, parent.height) * (parent.appIcon ? 0.6 : 0.42)
            color: Theme.faint
        }
    }
    Image {
        id: img
        anchors.fill: parent
        visible: false
        asynchronous: true
        cache: true
        fillMode: root.fillMode
        sourceSize.width: Math.ceil(root.width * 2)
        sourceSize.height: Math.ceil(root.height * 2)
        smooth: true
        mipmap: true
    }
    Rectangle {
        id: mask
        anchors.fill: parent
        radius: root.radius
        visible: false
        layer.enabled: true
    }
    MultiEffect {
        anchors.fill: parent
        source: img
        visible: img.status === Image.Ready
        maskEnabled: true
        maskSource: mask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
    }
}
