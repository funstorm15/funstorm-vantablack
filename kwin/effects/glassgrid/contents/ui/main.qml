import QtQuick
import org.kde.kwin as KWinComponents

// Glass Grid: Meta+G lays every open window out as liquid-glass tiles over the wallpaper.
KWinComponents.SceneEffect {
    id: effect

    property bool activated: false
    property bool allDesktops: false
    readonly property int duration: 320

    delegate: Component { ScreenGrid {} }

    KWinComponents.ShortcutHandler {
        name: "Glass Grid Toggle"
        text: "Toggle Glass Grid (all windows)"
        sequence: "Meta+G"
        onActivated: effect.toggle()
    }

    Timer {
        id: hideTimer
        interval: effect.duration
        onTriggered: effect.visible = false
    }

    function toggle() { activated ? deactivate() : activate() }
    function activate() {
        if (activated) return
        hideTimer.stop()
        allDesktops = false
        visible = true
        activated = true
    }
    function deactivate() {
        if (!activated) return
        activated = false
        hideTimer.restart()
    }
}
