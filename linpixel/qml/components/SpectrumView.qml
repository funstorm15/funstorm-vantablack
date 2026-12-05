import QtQuick
import Linpixel
import ".."

// Music visual fed by the live spectrum (Spectrum, read from cava), coloured from the album art.
//   style "wave": three strands of light (the collapsed pill, the Home card)
//   style "bars": mirrored capsule bars around a glowing midline (the full player)
// Levels rise fast and fall slowly, so it moves like a meter, not like noise. Without cava it
// falls back to a soft beat-like motion. Renders only while `running`.
Item {
    id: root
    property string style: "wave"
    property bool running: false
    property color color: Media.artColor.valid && Media.artColor.hslLightness > 0 ? Media.artColor : Theme.accent
    property color color2: Theme.accent
    // Bars style puts bass in the middle; reversed puts it at the outer ends (useful when
    // something, like the cover, sits in the middle).
    property bool reversed: false

    // A colour that stays readable on dark glass: same hue, lifted lightness and saturation.
    function lift(c, l) { return Qt.hsla(c.hslHue < 0 ? 0.6 : c.hslHue, Math.max(c.hslSaturation, 0.55), Math.max(c.hslLightness, l), 1) }
    readonly property color c1: lift(color, 0.66)
    readonly property color c2: lift(color2, 0.74)

    property var lv: []           // smoothed 32 bands
    property real energy: 0
    property real t: 0
    property real beat: 0.2
    property real nextBeat: 0

    FrameAnimation {
        running: root.running && root.visible
        // 60 updates a second are plenty for a visualizer; at 165 Hz every extra frame also makes
        // KWin redo the glass refraction under the notch.
        property real acc: 0
        onTriggered: {
            acc += frameTime
            if (acc < 0.0155)
                return
            var dt = Math.min(acc, 0.05)
            acc = 0
            root.t += dt
            var src = Spectrum.live ? Spectrum.bars : null
            if (!src) {                                   // fallback: a soft pulse at a typical tempo
                if (root.t >= root.nextBeat) { root.beat = 0.35 + Math.random() * 0.6; root.nextBeat = root.t + 0.42 + Math.random() * 0.12 }
                root.beat += (0.12 - root.beat) * Math.min(1, dt * 3)
            }
            var out = new Array(32), sum = 0
            var up = Math.min(1, dt * 28), down = Math.min(1, dt * 7)
            for (var i = 0; i < 32; ++i) {
                var target = src ? src[i] : root.beat * (0.55 + 0.45 * Math.sin(root.t * (1.3 + i * 0.17) + i)) * (1 - i / 48)
                var prev = root.lv.length === 32 ? root.lv[i] : 0
                var v = prev + (target - prev) * (target > prev ? up : down)
                out[i] = v; sum += v
            }
            root.lv = out
            root.energy += (Math.min(1, sum / 32 * 2.2) - root.energy) * Math.min(1, dt * 10)
        }
    }
    onRunningChanged: if (!running) { lv = []; energy = 0 }

    function v(k) { return lv[reversed ? 31 - k : k] }
    function b(i) { return lv.length === 32 ? Qt.vector4d(v(i), v(i + 1), v(i + 2), v(i + 3)) : Qt.vector4d(0, 0, 0, 0) }

    ShaderEffect {
        anchors.fill: parent
        visible: root.running
        property vector2d itemSize: Qt.vector2d(width, height)
        property real t: root.t
        property real energy: root.energy
        property color c1: root.c1
        property color c2: root.c2
        property vector4d b0: root.b(0)
        property vector4d b1: root.b(4)
        property vector4d b2: root.b(8)
        property vector4d b3: root.b(12)
        property vector4d b4: root.b(16)
        property vector4d b5: root.b(20)
        property vector4d b6: root.b(24)
        property vector4d b7: root.b(28)
        fragmentShader: root.style === "bars" ? "qrc:/qml/shaders/eq.frag.qsb" : "qrc:/qml/shaders/wave.frag.qsb"
    }
}
