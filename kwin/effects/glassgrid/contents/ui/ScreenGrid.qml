import QtQuick
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import org.kde.kwin as KWinComponents

// One screen of the Glass Grid. Windows fly from where they are into a grid of liquid-glass
// tiles (the demo's refraction, run on the real wallpaper); click one to go to it.
Item {
    id: root
    focus: true

    readonly property QtObject targetScreen: KWinComponents.SceneView.screen
    readonly property QtObject currentDesktop: KWinComponents.Workspace.currentDesktop
    property real t: 0                       // 0 = real window places, 1 = grid
    Behavior on t { NumberAnimation { duration: effect.duration; easing.type: effect.activated ? Easing.OutQuint : Easing.InOutCubic } }
    Component.onCompleted: { t = Qt.binding(() => effect.activated ? 1 : 0); forceActiveFocus() }

    property int selected: -1
    property var wins: []

    // ---------------------------------------------------------------- windows
    KWinComponents.WindowFilterModel {
        id: filterModel
        activity: KWinComponents.Workspace.currentActivity
        desktop: effect.allDesktops ? null : root.currentDesktop
        screenName: root.targetScreen.name
        windowType: ~KWinComponents.WindowFilterModel.Dock & ~KWinComponents.WindowFilterModel.Desktop
                    & ~KWinComponents.WindowFilterModel.Notification & ~KWinComponents.WindowFilterModel.CriticalNotification
        windowModel: KWinComponents.WindowModel {}
    }
    Instantiator {
        id: collector
        model: filterModel
        delegate: QtObject { required property QtObject window }
        onObjectAdded: Qt.callLater(root.rebuild)
        onObjectRemoved: Qt.callLater(root.rebuild)
    }
    function rebuild() {
        if (!effect.activated) return            // closing: keep the tiles as they are
        const a = []
        for (let i = 0; i < collector.count; ++i) {
            const o = collector.objectAt(i)
            const w = o ? o.window : null
            if (w && w.normalWindow && !w.skipSwitcher && w.resourceClass !== "linpixel")
                a.push(w)
        }
        a.sort((x, y) => y.stackingOrder - x.stackingOrder)   // most recently used first
        wins = a
        if (selected >= wins.length) selected = wins.length - 1
    }

    function go(w) {
        if (!w) return
        if (!w.onAllDesktops && w.desktops.length && w.desktops.indexOf(KWinComponents.Workspace.currentDesktop) < 0)
            KWinComponents.Workspace.currentDesktop = w.desktops[0]
        if (w.minimized) w.minimized = false
        KWinComponents.Workspace.activeWindow = w
        effect.deactivate()
    }

    // ---------------------------------------------------------------- layout
    readonly property real s: 1
    readonly property real marginTop: 104
    readonly property real marginBottom: 92
    readonly property real marginSide: 44
    readonly property real gap: 18
    readonly property real pad: 10
    readonly property real titleH: 30
    readonly property real areaW: width - 2 * marginSide
    readonly property real areaH: height - marginTop - marginBottom
    readonly property int cols: {
        const n = wins.length
        if (n === 0) return 1
        let best = 1, bestS = 0
        for (let c = 1; c <= n; ++c) {
            const r = Math.ceil(n / c)
            const cw = (areaW - (c - 1) * gap) / c - 2 * pad
            const ch = (areaH - (r - 1) * gap) / r - 2 * pad - titleH
            const sz = Math.min(cw, ch * 1.6)
            if (sz > bestS) { bestS = sz; best = c }
        }
        return best
    }
    readonly property int rows: Math.max(1, Math.ceil(wins.length / cols))
    readonly property real cellW: Math.min(600, (areaW - (cols - 1) * gap) / cols)
    readonly property real cellH: Math.min(440, (areaH - (rows - 1) * gap) / rows)

    // ---------------------------------------------------------------- backdrop: the wallpaper
    Item {
        id: back
        anchors.fill: parent
        Repeater {
            model: KWinComponents.WindowFilterModel {
                activity: KWinComponents.Workspace.currentActivity
                screenName: root.targetScreen.name
                windowType: KWinComponents.WindowFilterModel.Desktop
                windowModel: KWinComponents.WindowModel {}
            }
            KWinComponents.WindowThumbnail {
                wId: model.window.internalId
                x: model.window.x - root.targetScreen.geometry.x
                y: model.window.y - root.targetScreen.geometry.y
                width: model.window.width
                height: model.window.height
            }
        }
    }
    ShaderEffectSource { id: backTex; sourceItem: back; live: true; hideSource: false; visible: false }
    Rectangle { anchors.fill: parent; color: "black"; opacity: 0.22 * root.t }
    // A soft shade behind the header so it reads over desktop icons and bright wallpapers.
    Rectangle {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: 150
        opacity: root.t
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.42) }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.0) }
        }
    }

    MouseArea { anchors.fill: parent; onClicked: effect.deactivate() }

    // ---------------------------------------------------------------- header (the demo's h1 + p)
    Column {
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 30 }
        opacity: root.t
        spacing: 6
        layer.enabled: true
        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Qt.rgba(0, 0, 0, 0.55); shadowBlur: 0.7; shadowVerticalOffset: 1; shadowHorizontalOffset: 0 }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: effect.allDesktops ? "All windows" : (root.currentDesktop ? root.currentDesktop.name : "")
            color: "white"
            font { pixelSize: 30; weight: Font.Bold; letterSpacing: -0.6 }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.wins.length === 0 ? "No open windows" : root.wins.length + (root.wins.length === 1 ? " window" : " windows")
            color: Qt.rgba(1, 1, 1, 0.72)
            font.pixelSize: 15
        }
    }

    // ---------------------------------------------------------------- tiles
    Repeater {
        model: root.wins
        delegate: Item {
            id: tile
            required property var modelData
            required property int index
            readonly property QtObject win: modelData || null
            readonly property bool here: !win.minimized && (win.onAllDesktops || win.desktops.indexOf(root.currentDesktop) >= 0)
            readonly property bool sel: root.selected === index
            property real lift: hover.hovered || sel ? 1 : 0
            Behavior on lift { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

            // grid cell
            readonly property int row: Math.floor(index / root.cols)
            readonly property int col: index % root.cols
            readonly property int inRow: Math.min(root.cols, root.wins.length - row * root.cols)
            readonly property real rowW: inRow * root.cellW + (inRow - 1) * root.gap
            readonly property real gridH: root.rows * root.cellH + (root.rows - 1) * root.gap
            readonly property real cx: (root.width - rowW) / 2 + col * (root.cellW + root.gap)
            readonly property real cy: root.marginTop + (root.areaH - gridH) / 2 + row * (root.cellH + root.gap)
            // thumbnail size inside the cell, keeping the window's aspect
            readonly property real aspect: Math.max(0.3, win.width / Math.max(1, win.height))
            readonly property real maxTW: root.cellW - 2 * root.pad
            readonly property real maxTH: root.cellH - 2 * root.pad - root.titleH
            readonly property real tw: Math.min(maxTW, maxTH * aspect)
            readonly property real th: tw / aspect
            readonly property real cardW: tw + 2 * root.pad
            readonly property real cardH: th + 2 * root.pad + root.titleH
            readonly property real gx: cx + (root.cellW - cardW) / 2
            readonly property real gy: cy + (root.cellH - cardH) / 2
            // where the window really is (other desktops / minimized: from the middle, small)
            readonly property real fx: here ? win.x - root.targetScreen.geometry.x : root.width / 2 - tw / 2
            readonly property real fy: here ? win.y - root.targetScreen.geometry.y : root.height / 2 - th / 2
            readonly property real fw: here ? win.width : tw * 0.6
            readonly property real fh: here ? win.height : th * 0.6
            function mix(a, b) { return a + (b - a) * root.t }
            readonly property real k: 1 + 0.025 * lift     // hover lift

            // drop shadow
            ShaderEffect {
                x: tile.gx - 70; y: tile.gy - 70
                width: tile.cardW + 140; height: tile.cardH + 140
                opacity: root.t
                property vector2d itemSize: Qt.vector2d(width, height)
                property vector4d box: Qt.vector4d(70, 70, tile.cardW, tile.cardH)
                property real radius: 22
                property real offsetY: 14 + 4 * tile.lift
                property real spread: 46
                property real strength: 0.26 + 0.08 * tile.lift
                fragmentShader: Qt.resolvedUrl("shaders/shadow.frag.qsb")
            }
            // the glass card
            ShaderEffect {
                id: card
                x: tile.gx - tile.cardW * (tile.k - 1) / 2
                y: tile.gy - tile.cardH * (tile.k - 1) / 2
                width: tile.cardW * tile.k
                height: tile.cardH * tile.k
                opacity: root.t
                property variant back: backTex
                property vector2d itemSize: Qt.vector2d(width, height)
                property vector2d origin: Qt.vector2d(x, y)
                property vector2d backSize: Qt.vector2d(root.width, root.height)
                property real radius: 22
                property real bevel: 30
                property real lift: tile.lift
                fragmentShader: Qt.resolvedUrl("shaders/liquid.frag.qsb")
                HoverHandler { id: hover }

                Row {
                    x: root.pad + 2; y: card.height - root.titleH - 2
                    height: root.titleH
                    spacing: 8
                    layer.enabled: true
                    layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Qt.rgba(0, 0, 0, 0.55); shadowBlur: 0.6; shadowVerticalOffset: 1; shadowHorizontalOffset: 0 }
                    Kirigami.Icon { width: 18; height: 18; anchors.verticalCenter: parent.verticalCenter; source: tile.win.icon }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: card.width - 2 * root.pad - 26 - 30
                        text: tile.win.caption
                        color: "white"
                        elide: Text.ElideRight
                        font { pixelSize: 13; weight: Font.Medium }
                    }
                }
            }
            // the live window, flying from its real place into the card
            Item {
                id: thumbBox
                x: tile.mix(tile.fx, card.x + root.pad * tile.k)
                y: tile.mix(tile.fy, card.y + root.pad * tile.k)
                width: tile.mix(tile.fw, tile.tw * tile.k)
                height: tile.mix(tile.fh, tile.th * tile.k)
                opacity: tile.here ? 1 : root.t
                z: 2
                layer.enabled: true
                layer.effect: ShaderEffect {
                    property vector2d itemSize: Qt.vector2d(thumbBox.width, thumbBox.height)
                    property real radius: 12 * root.t
                    fragmentShader: Qt.resolvedUrl("shaders/round.frag.qsb")
                }
                KWinComponents.WindowThumbnail { anchors.fill: parent; wId: tile.win.internalId }
                Rectangle {                      // minimized: a soft veil
                    anchors.fill: parent
                    visible: tile.win.minimized
                    color: Qt.rgba(0, 0, 0, 0.35)
                }
            }
            // close button
            Rectangle {
                z: 3
                width: 26; height: 26; radius: 13
                x: card.x + card.width - width - 8; y: card.y + 8
                visible: root.t > 0.9
                opacity: hover.hovered ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 140 } }
                color: closeHover.hovered ? Qt.rgba(0.95, 0.3, 0.3, 0.9) : Qt.rgba(10 / 255, 10 / 255, 14 / 255, 0.6)
                border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.35)
                Text { anchors.centerIn: parent; text: "×"; color: "white"; font.pixelSize: 17 }
                HoverHandler { id: closeHover }
                TapHandler { onTapped: tile.win.closeWindow() }
            }
            MouseArea {
                x: card.x; y: card.y; width: card.width; height: card.height
                z: 1
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                onClicked: (m) => { if (m.button === Qt.MiddleButton) tile.win.closeWindow(); else root.go(tile.win) }
            }
        }
    }

    // ---------------------------------------------------------------- the demo's .seg control
    Rectangle {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 26 }
        opacity: root.t
        width: segRow.width + 8; height: segRow.height + 8
        radius: height / 2
        color: Qt.rgba(10 / 255, 10 / 255, 14 / 255, 0.42)
        Row {
            id: segRow
            anchors.centerIn: parent
            spacing: 4
            Repeater {
                model: [{ label: "This desktop", all: false }, { label: "All desktops", all: true }]
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool on: effect.allDesktops === modelData.all
                    width: segText.implicitWidth + 32; height: 36; radius: 18
                    color: on ? Qt.rgba(1, 1, 1, 0.92) : segHover.hovered ? Qt.rgba(1, 1, 1, 0.12) : "transparent"
                    Behavior on color { ColorAnimation { duration: 140 } }
                    Text {
                        id: segText
                        anchors.centerIn: parent
                        text: modelData.label
                        color: parent.on ? "#111111" : "white"
                        font { pixelSize: 14; weight: Font.DemiBold }
                    }
                    HoverHandler { id: segHover }
                    TapHandler { onTapped: { effect.allDesktops = modelData.all; root.selected = -1 } }
                }
            }
        }
    }

    // ---------------------------------------------------------------- keyboard
    Keys.onPressed: (e) => {
        const n = wins.length
        if (e.key === Qt.Key_Escape) { effect.deactivate(); e.accepted = true; return }
        if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) { effect.allDesktops = !effect.allDesktops; selected = -1; e.accepted = true; return }
        if (n === 0) return
        if (selected < 0 && [Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down].indexOf(e.key) >= 0) { selected = 0; e.accepted = true; return }
        if (e.key === Qt.Key_Right) selected = Math.min(n - 1, selected + 1)
        else if (e.key === Qt.Key_Left) selected = Math.max(0, selected - 1)
        else if (e.key === Qt.Key_Down) selected = Math.min(n - 1, selected + cols)
        else if (e.key === Qt.Key_Up) selected = Math.max(0, selected - cols)
        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) go(wins[Math.max(0, selected)])
        else if (e.key === Qt.Key_Delete && selected >= 0) wins[selected].closeWindow()
        else return
        e.accepted = true
    }
}
