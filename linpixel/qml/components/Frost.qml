import QtQuick
import ".."

// Put inside a surface to get frosted glass behind it (drawn by the notch's frost layer, under the
// clear liquid-glass body). Follows the surface's geometry, visibility and corner radius.
Item {
    id: frost
    property Item surface: null
    readonly property real radius: surface && surface.radius !== undefined ? surface.radius : Theme.radiusCard

    Component.onCompleted: { surface = parent; Notch.addCard(frost) }
    Component.onDestruction: Notch.removeCard(frost)
    Connections {
        target: frost.surface
        function onXChanged() { Notch.cardsMoved() }
        function onYChanged() { Notch.cardsMoved() }
        function onWidthChanged() { Notch.cardsMoved() }
        function onHeightChanged() { Notch.cardsMoved() }
        function onVisibleChanged() { Notch.cardsMoved() }
    }
}
