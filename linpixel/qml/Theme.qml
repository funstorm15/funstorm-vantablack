pragma Singleton
import QtQuick
import Linpixel

// Surface themes plus spacing, radii, type and motion.
QtObject {
    id: theme

    readonly property var palettes: ({
        vantaglass: { label: "Vanta glass",  surface: "#7a07080b", pill: "#5208090d", chip: "#6b111319", card: "#4513151c", cardHover: "#5e1c202b", stroke: "#28ffffff", text: "#f4f6fa", dim: "#dcf4f6fa", faint: "#a8f4f6fa", accent: "#9ab8ff", light: false, blur: true },
        smoke:      { label: "Smoked glass", surface: "#450a0a0e", pill: "#900a0a0e", chip: "#6b0a0a0e", card: "#590a0a0e", cardHover: "#700a0a0e", stroke: "#24ffffff", text: "#ffffff", dim: "#b8ffffff", faint: "#78ffffff", accent: "#ffffff", light: false, blur: true },
        glass:      { label: "Liquid glass", surface: "#b80d0e12", card: "#1affffff", cardHover: "#29ffffff", stroke: "#26ffffff", text: "#f5f6f8", dim: "#b3f5f6f8", faint: "#73f5f6f8", accent: "#7aa2ff", light: false, blur: true },
        orchid:     { label: "Orchid glass", surface: "#b81b1030", card: "#1fffffff", cardHover: "#30ffffff", stroke: "#33ffb3ec", text: "#fff6fd", dim: "#c2fff6fd", faint: "#80fff6fd", accent: "#ff7ad9", light: false, blur: true },
        black:      { label: "Black",        surface: "#f20a0a0c", card: "#15ffffff", cardHover: "#22ffffff", stroke: "#1fffffff", text: "#f2f2f2", dim: "#a8f2f2f2", faint: "#6bf2f2f2", accent: "#7aa2ff", light: false, blur: false },
        oled:       { label: "Pure black",   surface: "#ff000000", card: "#ff111113", cardHover: "#ff1b1b1f", stroke: "#ff222226", text: "#ffffff", dim: "#adffffff", faint: "#70ffffff", accent: "#ffffff", light: false, blur: false },
        graphite:   { label: "Graphite",     surface: "#f2202226", card: "#14ffffff", cardHover: "#22ffffff", stroke: "#1fffffff", text: "#eceef2", dim: "#a8eceef2", faint: "#6beceef2", accent: "#8ab4f8", light: false, blur: false },
        white:      { label: "Pure white",   surface: "#f5fbfbfd", card: "#0d000000", cardHover: "#17000000", stroke: "#14000000", text: "#16171a", dim: "#a616171a", faint: "#6b16171a", accent: "#2f6fed", light: true,  blur: false },
        blush:      { label: "Blush",        surface: "#f2fbe9ec", card: "#12a3354f", cardHover: "#1fa3354f", stroke: "#1fa3354f", text: "#3a1520", dim: "#a63a1520", faint: "#6b3a1520", accent: "#c2456a", light: true,  blur: false },
        lilac:      { label: "Lilac",        surface: "#f2efeafb", card: "#125b3fb0", cardHover: "#1f5b3fb0", stroke: "#1f5b3fb0", text: "#241a3d", dim: "#a6241a3d", faint: "#6b241a3d", accent: "#6d4fd6", light: true,  blur: false },
        apricot:    { label: "Apricot",      surface: "#f2fdeee3", card: "#12b5622d", cardHover: "#1fb5622d", stroke: "#1fb5622d", text: "#3b2114", dim: "#a63b2114", faint: "#6b3b2114", accent: "#e0763a", light: true,  blur: false },
        petal:      { label: "Petal glass",  surface: "#c0fde8f0", card: "#14d0507a", cardHover: "#22d0507a", stroke: "#26d0507a", text: "#3d1426", dim: "#a63d1426", faint: "#6b3d1426", accent: "#e0588a", light: true,  blur: true }
    })
    readonly property var names: ["vantaglass", "smoke", "glass", "orchid", "petal", "black", "oled", "graphite", "white", "blush", "lilac", "apricot"]
    // Theme keys from earlier versions.
    readonly property var renamed: ({ candy: "orchid", sakura: "petal", rose: "blush", lavender: "lilac", peach: "apricot" })

    readonly property var p: palettes[Config.theme] || palettes[renamed[Config.theme]] || palettes.glass
    readonly property bool light: p.light
    readonly property color surface: p.surface
    readonly property color card: p.card
    // Collapsed pill and peeks: a small surface over anything needs more tint to stay legible.
    readonly property color pillSurface: p.pill || p.surface
    // Frosted capsule behind the header controls on glass themes.
    readonly property color chip: p.chip || p.card
    readonly property color cardHover: p.cardHover
    readonly property color stroke: p.stroke
    readonly property color text: p.text
    readonly property color dim: p.dim
    readonly property color faint: p.faint
    readonly property bool blur: p.blur && Config.blur
    readonly property color themeAccent: p.accent
    readonly property color accent: Config.accent !== "" ? Config.accent
                                   : (Config.albumTint && Media.hasPlayer && Media.artUrl !== "" ? tune(Media.artColor) : p.accent)
    readonly property color onAccent: accent.hslLightness > 0.62 ? "#1c1c1e" : "#ffffff"
    readonly property color success: light ? "#1f9d55" : "#4ade80"
    readonly property color warning: light ? "#c27803" : "#fbbf24"
    readonly property color danger: light ? "#d13b3b" : "#f87171"

    readonly property real s: Math.max(0.8, Math.min(1.4, Number(Config.scale) || 1))
    readonly property int pillHeight: Math.round(32 * s)
    readonly property int panelWidth: Math.round(576 * s)
    readonly property int panelHeight: Math.round(276 * s)
    readonly property int radiusPanel: Math.round(24 * s)
    readonly property int radiusCard: Math.round(14 * s)
    readonly property int radiusControl: Math.round(10 * s)
    readonly property int gap: Math.round(8 * s)
    readonly property int pad: Math.round(14 * s)

    readonly property string font: "Geist"
    readonly property string mono: "Geist Mono"     // times and numbers
    readonly property int fontSmall: Math.round(11 * s)
    readonly property int fontBody: Math.round(13 * s)
    readonly property int fontTitle: Math.round(15 * s)
    readonly property int fontBig: Math.round(26 * s)

    readonly property bool motion: !Config.reduceMotion
    function dur(ms) { return motion ? ms : 0 }

    // Album colors can be too dark or too pale to read as an accent: clamp them.
    function tune(c) {
        var l = light ? Math.min(0.48, Math.max(0.32, c.hslLightness)) : Math.min(0.72, Math.max(0.55, c.hslLightness))
        return Qt.hsla(c.hslHue < 0 ? 0 : c.hslHue, Math.min(0.85, c.hslSaturation + 0.1), l, 1)
    }
    function alpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

    function timeAgo(ms) {
        var d = (Date.now() - ms) / 1000
        if (d < 45) return "now"
        if (d < 3600) return Math.round(d / 60) + "m"
        if (d < 86400) return Math.round(d / 3600) + "h"
        return Math.round(d / 86400) + "d"
    }
    function clock(ms) {
        if (!(ms > 0)) return "0:00"
        var t = Math.floor(ms / 1000), m = Math.floor(t / 60), sec = t % 60
        if (m >= 60) return Math.floor(m / 60) + ":" + String(m % 60).padStart(2, "0") + ":" + String(sec).padStart(2, "0")
        return m + ":" + String(sec).padStart(2, "0")
    }
}
