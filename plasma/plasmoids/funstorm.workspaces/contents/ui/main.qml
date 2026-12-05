import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Effects
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.kde.taskmanager as TaskManager

// Virtual desktop switcher. The active desktop sits under a glass water drop.
// Switching desktops makes the drop flow: a "head" blob races to the new number, the
// "tail" blob lags behind on a softer spring, a thinning neck joins them (metaball),
// and the two springs overshoot so the drop wobbles as it settles.
PlasmoidItem {
    id: root
    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    readonly property int cellSize: 24
    readonly property int cellSpacing: 3

    TaskManager.VirtualDesktopInfo { id: vdi }
    TaskManager.ActivityInfo { id: activityInfo }

    P5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: function(source) { disconnectSource(source) }
    }

    function switchTo(index) {
        exec.connectSource("qdbus6 org.kde.kglobalaccel /component/kwin org.kde.kglobalaccel.Component.invokeShortcut 'Switch to Desktop " + (index + 1) + "'")
    }

    fullRepresentation: MouseArea {

        // Liquid-glass rim around the colorizer bubble (the bubble is this widget plus the
        // colorizer margins (6 px sides, 5 top, 0 bottom), radius 15): light from the top-left, bevel glow, lens shade.
        ShaderEffect {
            anchors { fill: parent; leftMargin: -6; rightMargin: -6; topMargin: 0; bottomMargin: 0 }
            visible: width > 14
            property vector2d itemSize: Qt.vector2d(width, height)
            property real radius: 15
            property real flatTop: 0
            property real strength: 0.9
            property real bevel: 12
            fragmentShader: Qt.resolvedUrl("glassrim.frag.qsb")
        }
        id: area
        Layout.preferredWidth: row.implicitWidth + 10
        Layout.minimumWidth: Layout.preferredWidth
        Layout.fillHeight: true
        acceptedButtons: Qt.NoButton
        onWheel: function(wheel) {
            var cur = vdi.desktopIds.indexOf(vdi.currentDesktop)
            var n = vdi.numberOfDesktops
            if (wheel.angleDelta.y < 0) root.switchTo((cur + 1) % n)
            else root.switchTo((cur - 1 + n) % n)
        }

        readonly property int currentIndex: Math.max(0, vdi.desktopIds.indexOf(vdi.currentDesktop))
        readonly property real slot: root.cellSize + root.cellSpacing
        function centerOf(i) { return row.x + i * slot + root.cellSize / 2 }

        // ============================================================== the drop
        Item {
            id: drop
            anchors.fill: parent

            readonly property real r: root.cellSize / 2      // resting radius
            readonly property real cy: height / 2
            readonly property real target: area.centerOf(area.currentIndex)

            // ---- physics state (px, px/s). Head = front blob, tail = back blob.
            property real gx: target   // eased goal the head chases (gives an S-curve start)
            property real gv: 0
            property real hx: target
            property real hv: 0
            property real tx: target
            property real tv: 0
            property real wob: 0        // vertical bulge (+) / squash (-)
            property real wobv: 0
            property real prevDist: 0
            property bool settled: true
            property int dir: 1         // direction of travel
            property bool ready: false
            Component.onCompleted: { gx = hx = tx = target; ready = true }
            onTargetChanged: if (ready) { dir = target >= hx ? 1 : -1; settled = false }

            // Head: critically damped spring toward the target (accelerates smoothly, never
            // overshoots). Tail: dragged by surface tension toward the head; it cannot pass
            // the head, it merges into it. The speed at which the stretch releases drives a
            // vertical jiggle, so the drop bulges and wobbles a few times as it lands.
            readonly property real kGoal: 400
            readonly property real cGoal: 2 * Math.sqrt(kGoal)
            readonly property real kHead: 500
            readonly property real cHead: 2 * Math.sqrt(kHead)
            readonly property real kTens: 45
            readonly property real cTens: 2 * Math.sqrt(kTens) * 0.7
            readonly property real kWob: 380
            readonly property real cWob: 2 * Math.sqrt(kWob) * 0.18
            readonly property real wobCoupling: 0.09

            function step(dt) {
                var n = Math.max(1, Math.ceil(dt / (1 / 240)))
                var h = Math.min(dt, 0.05) / n
                for (var i = 0; i < n; ++i) {
                    gv += (kGoal * (target - gx) - cGoal * gv) * h
                    gx += gv * h
                    hv += (kHead * (gx - hx) - cHead * hv) * h
                    hx += hv * h
                    tv += (kTens * (hx - tx) + cTens * (hv - tv)) * h
                    tx += tv * h
                    // the tail never overtakes the head: it merges
                    if ((tx - hx) * dir > 0) { tx = hx; tv = hv }
                    var d = Math.abs(hx - tx)
                    var dd = (d - prevDist) / h
                    prevDist = d
                    wobv += (-kWob * wob - cWob * wobv - wobCoupling * dd) * h
                    wob += wobv * h
                    wob = Math.max(-0.22, Math.min(0.22, wob))
                }
                if (Math.abs(target - hx) < 0.05 && Math.abs(target - tx) < 0.05
                        && Math.abs(hv) + Math.abs(tv) + Math.abs(gv) < 0.5 && Math.abs(target - gx) < 0.05 && Math.abs(wob) < 0.002 && Math.abs(wobv) < 0.05) {
                    gx = hx = tx = target; gv = hv = tv = wob = wobv = 0; prevDist = 0
                    settled = true
                }
            }
            FrameAnimation {
                running: !drop.settled
                onTriggered: drop.step(frameTime)
            }

            // ---- shape: two blobs + neck, constant area (stretched drop gets thinner)
            readonly property real dist: Math.abs(hx - tx)
            readonly property real k: Math.min(1, dist / area.slot)
            // capsule area pi*rho^2 + 2*rho*L == pi*r^2  →  rho
            readonly property real rho: (-dist + Math.sqrt(dist * dist + Math.PI * Math.PI * r * r)) / Math.PI
            readonly property real headR: rho * (1 + 0.14 * k * k)
            readonly property real tailR: rho * (1 - 0.28 * k * k)
            readonly property real leftX: Math.min(hx, tx)
            readonly property real rightX: Math.max(hx, tx)
            readonly property real leftR: hx <= tx ? headR : tailR
            readonly property real rightR: hx <= tx ? tailR : headR
            // the neck only pinches once the drop is clearly stretched (no notches near rest)
            readonly property real pinch: Math.min(0.58, Math.pow(Math.max(0, dist - 0.7 * r) / r, 1.3) * 0.32)
            readonly property real waist: Math.min(leftR, rightR) * (1 - pinch)
            readonly property real sy: 1 + wob            // vertical scale of the blobs
            readonly property real sx: 1 - 0.6 * wob      // horizontal, keeps volume

            // bounding box (for gradients / highlights)
            readonly property real bx: leftX - leftR * sx
            readonly property real bw: rightX + rightR * sx - bx
            readonly property real bh: 2 * Math.max(leftR, rightR) * sy
            readonly property real by: cy - bh / 2

            function blobPath() {
                var c = cy
                var l = leftX, rr = rightX
                var lrx = leftR * sx, lry = leftR * sy, rrx = rightR * sx, rry = rightR * sy
                if (rr - l < 0.4) {
                    var RX = Math.max(lrx, rrx), RY = Math.max(lry, rry)
                    return "M " + (l - RX) + " " + c
                         + " A " + RX + " " + RY + " 0 1 1 " + (l + RX) + " " + c
                         + " A " + RX + " " + RY + " 0 1 1 " + (l - RX) + " " + c + " Z"
                }
                var m = (l + rr) / 2, w = waist * sy
                var a = (m - l), b = (rr - m)
                // left cap from bottom to top, top edge with pinched neck, right cap, bottom edge
                return "M " + l + " " + (c - lry)
                     + " C " + (l + a * 0.55) + " " + (c - lry) + " " + (m - a * 0.35) + " " + (c - w) + " " + m + " " + (c - w)
                     + " C " + (m + b * 0.35) + " " + (c - w) + " " + (rr - b * 0.55) + " " + (c - rry) + " " + rr + " " + (c - rry)
                     + " A " + rrx + " " + rry + " 0 0 1 " + rr + " " + (c + rry)
                     + " C " + (rr - b * 0.55) + " " + (c + rry) + " " + (m + b * 0.35) + " " + (c + w) + " " + m + " " + (c + w)
                     + " C " + (m - a * 0.35) + " " + (c + w) + " " + (l + a * 0.55) + " " + (c + lry) + " " + l + " " + (c + lry)
                     + " A " + lrx + " " + lry + " 0 0 1 " + l + " " + (c - lry) + " Z"
            }
            readonly property string path: blobPath()

            // ---- body: clear centre, bright fresnel rim, soft shadow under the drop
            Shape {
                id: body
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                layer.enabled: true
                layer.samples: 4
                layer.effect: MultiEffect {
                    shadowEnabled: true
                    shadowColor: "#000000"
                    shadowOpacity: 0.38
                    shadowBlur: 0.45
                    shadowVerticalOffset: 1.5
                    shadowHorizontalOffset: 0
                }
                ShapePath {
                    strokeWidth: 1.6
                    strokeColor: Qt.rgba(0, 0, 0, 0.22)
                    fillColor: "transparent"
                    PathSvg { path: drop.path }
                }
                ShapePath {
                    strokeWidth: 0.9
                    strokeColor: Qt.rgba(1, 1, 1, 0.50)
                    fillGradient: RadialGradient {
                        centerX: drop.bx + drop.bw * 0.5
                        centerY: drop.by + drop.bh * 0.58
                        centerRadius: Math.max(drop.bw, drop.bh) * 0.62
                        focalX: centerX
                        focalY: centerY
                        GradientStop { position: 0.00; color: Qt.rgba(1, 1, 1, 0.04) }
                        GradientStop { position: 0.55; color: Qt.rgba(1, 1, 1, 0.10) }
                        GradientStop { position: 0.85; color: Qt.rgba(1, 1, 1, 0.26) }
                        GradientStop { position: 1.00; color: Qt.rgba(1, 1, 1, 0.42) }
                    }
                    PathSvg { path: drop.path }
                }
            }

            // ---- inner light (masked to the drop shape)
            Shape {
                id: mask
                anchors.fill: parent
                visible: false
                layer.enabled: true
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeWidth: -1
                    fillColor: "white"
                    PathSvg { path: drop.path }
                }
            }
            Item {
                id: inner
                anchors.fill: parent
                visible: false
                layer.enabled: true

                // darker lower rim: light passing through the bottom of a drop
                Rectangle {
                    x: drop.bx; y: drop.by; width: drop.bw; height: drop.bh
                    radius: height / 2
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.0) }
                        GradientStop { position: 0.62; color: Qt.rgba(0, 0, 0, 0.0) }
                        GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.16) }
                    }
                }
                // soft specular reflection: an ellipse high on the drop, slightly left
                Rectangle {
                    id: spec
                    readonly property real rx: drop.bw * 0.31
                    readonly property real ry: drop.bh * 0.17
                    x: drop.bx + drop.bw * 0.42 - rx
                    y: drop.by + drop.bh * 0.26 - rx
                    width: 2 * rx; height: 2 * rx
                    radius: rx
                    transform: [
                        Scale { origin.x: spec.rx; origin.y: spec.rx; yScale: spec.ry / Math.max(1, spec.rx) },
                        Rotation { origin.x: spec.rx; origin.y: spec.rx; angle: -6 }
                    ]
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.78) }
                        GradientStop { position: 0.7; color: Qt.rgba(1, 1, 1, 0.12) }
                        GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.0) }
                    }
                }
                // caustic: light focused through the drop onto its lower inside edge
                Rectangle {
                    id: caus
                    readonly property real rx: drop.bw * 0.27
                    readonly property real ry: drop.bh * 0.10
                    x: drop.bx + drop.bw * 0.52 - rx
                    y: drop.by + drop.bh * 0.82 - rx
                    width: 2 * rx; height: 2 * rx
                    radius: rx
                    transform: Scale { origin.x: caus.rx; origin.y: caus.rx; yScale: caus.ry / Math.max(1, caus.rx) }
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.0) }
                        GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.34) }
                    }
                }
            }
            MultiEffect {
                anchors.fill: parent
                source: inner
                maskEnabled: true
                maskSource: mask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 0.5
                blurEnabled: true
                blur: 0.8
                blurMax: 8
            }
            // sharp glint on top (not blurred)
            Rectangle {
                x: drop.bx + drop.bw * 0.25
                y: drop.by + drop.bh * 0.17
                width: 3.0; height: 2.0
                radius: 1.0
                rotation: -28
                color: Qt.rgba(1, 1, 1, 0.92)
                antialiasing: true
            }
        }

        // ============================================================== numbers
        RowLayout {
            id: row
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: root.cellSpacing

            Repeater {
                model: vdi.desktopIds
                delegate: MouseArea {
                    id: cell
                    required property var modelData
                    required property int index
                    readonly property bool active: vdi.currentDesktop === modelData
                    readonly property bool occupied: tasks.count > 0
                    // how much of the drop is over this number right now (lens magnification)
                    readonly property real under: Math.max(0, 1 - Math.abs((drop.hx * 0.6 + drop.tx * 0.4) - area.centerOf(index)) / (root.cellSize * 0.9))
                    Layout.preferredWidth: root.cellSize
                    Layout.preferredHeight: root.cellSize
                    Layout.alignment: Qt.AlignVCenter
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.switchTo(index)

                    TaskManager.TasksModel {
                        id: tasks
                        filterByVirtualDesktop: true
                        virtualDesktop: cell.modelData
                        filterByActivity: true
                        activity: activityInfo.currentActivity
                        groupMode: TaskManager.TasksModel.GroupDisabled
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: height / 2
                        color: Qt.rgba(1, 1, 1, cell.containsMouse && !cell.active ? 0.10 : 0)
                        Behavior on color { ColorAnimation { duration: 140 } }
                    }

                    Text {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: cell.occupied && !cell.active ? -1 : 0
                        text: String(cell.index + 1)
                        font.family: "Inter Display"
                        font.pixelSize: 12
                        font.weight: cell.active ? Font.Bold : Font.Medium
                        color: "#ffffff"
                        scale: 1 + 0.18 * cell.under
                        opacity: Math.max(cell.under, cell.occupied ? 0.9 : (cell.containsMouse ? 0.85 : 0.62))
                        // The demo's soft text shadow: keeps the digits readable on bright wallpapers.
                        layer.enabled: true
                        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Qt.rgba(0, 0, 0, 0.6); shadowBlur: 0.5; shadowVerticalOffset: 1; shadowHorizontalOffset: 0 }
                    }

                    Rectangle {
                        visible: cell.occupied && !cell.active
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 2
                        width: 4; height: 4; radius: 2
                        color: Qt.rgba(1, 1, 1, 0.75)
                    }
                }
            }
        }
    }
}
