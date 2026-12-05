import QtQuick
import ".."

// "Now playing" as a small glass vial of water (shaders/water.frag): the surface rolls with
// travelling waves, bubbles rise, and the agitation follows a smoothed, beat-like energy.
// It does not record audio (no monitor stream, no "recording" indicator): the energy is a
// soft pulse at a typical tempo with random accents, eased with a spring so it moves like liquid.
// Rendered on the GPU only while `running`; a paused track costs nothing.
Item {
    id: root
    property bool running: false
    property color color: Theme.accent
    // Kept for callers that sized the old bar visualizer.
    property int bars: 4
    property real barWidth: 3 * Theme.s
    implicitWidth: Math.round(15 * Theme.s)
    implicitHeight: Math.round(16 * Theme.s)
    width: implicitWidth
    height: implicitHeight

    property real energy: 0.2      // spring-smoothed
    property real target: 0.2
    property real vel: 0
    property real t: 0
    property real nextBeat: 0

    FrameAnimation {
        running: root.running && root.visible
        onTriggered: {
            var dt = Math.min(frameTime, 0.05)
            root.t += dt
            // a beat roughly every 0.48 s (125 bpm), with random strength and the odd skip
            if (root.t >= root.nextBeat) {
                root.target = Math.random() < 0.15 ? 0.15 : 0.35 + Math.random() * 0.65
                root.nextBeat = root.t + 0.42 + Math.random() * 0.12
            }
            root.target += (0.12 - root.target) * Math.min(1, dt * 2.2)       // decay between beats
            var k = 90, c = 2 * Math.sqrt(k) * 0.55                           // underdamped: sloshes a bit
            root.vel += (k * (root.target - root.energy) - c * root.vel) * dt
            root.energy = Math.max(0, Math.min(1, root.energy + root.vel * dt))
        }
    }
    // Settle the water when playback stops.
    onRunningChanged: if (!running) { energy = 0.12; vel = 0 }

    ShaderEffect {
        anchors.fill: parent
        property vector2d itemSize: Qt.vector2d(width, height)
        property real t: root.t
        property real energy: root.energy
        property real level: 0.52 + 0.08 * root.energy
        property color tint: root.color
        fragmentShader: "qrc:/qml/shaders/water.frag.qsb"
    }
}
