import QtQuick
import QtQuick.Shapes
import Linpixel
import ".."

// A bold ring gauge: thick track, rounded fill, the value large in the middle.
Item {
    id: root
    property real value: 0              // 0..1
    property string centerText
    property string label
    property color color: Theme.accent
    property real diameter: 72 * Theme.s
    readonly property real stroke: Math.max(5, Math.round(diameter * 0.1))

    implicitWidth: diameter
    implicitHeight: diameter + labelText.height + 4 * Theme.s

    Shape {
        id: ring
        width: root.diameter; height: root.diameter
        anchors.horizontalCenter: parent.horizontalCenter
        preferredRendererType: Shape.CurveRenderer
        readonly property real r: root.diameter / 2 - root.stroke / 2
        ShapePath {
            strokeColor: Theme.alpha(Theme.text, 0.08); strokeWidth: root.stroke; fillColor: "transparent"; capStyle: ShapePath.RoundCap
            PathAngleArc { centerX: root.diameter / 2; centerY: root.diameter / 2; radiusX: ring.r; radiusY: ring.r; startAngle: -90; sweepAngle: 360 }
        }
        ShapePath {
            strokeColor: root.color; strokeWidth: root.stroke; fillColor: "transparent"; capStyle: ShapePath.RoundCap
            Behavior on strokeColor { ColorAnimation { duration: Theme.dur(300) } }
            PathAngleArc {
                centerX: root.diameter / 2; centerY: root.diameter / 2; radiusX: ring.r; radiusY: ring.r; startAngle: -90
                sweepAngle: 360 * Math.max(0.005, Math.min(1, root.value))
                Behavior on sweepAngle { enabled: Theme.motion; NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
            }
        }
    }
    Text {
        anchors.centerIn: ring
        text: root.centerText
        color: Theme.text
        font.pixelSize: Math.round(root.diameter * 0.24)
        font.weight: Font.Bold
        font.family: Theme.mono; font.features: { "tnum": 1 }
    }
    Text {
        id: labelText
        anchors { top: ring.bottom; topMargin: 4 * Theme.s; horizontalCenter: parent.horizontalCenter }
        text: root.label
        color: Theme.dim
        font.pixelSize: Theme.fontSmall
        font.weight: Font.Medium
    }
}
