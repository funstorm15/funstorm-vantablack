import QtQuick
import QtQuick.Window
import QtQuick.Effects
import Linpixel
import org.kde.kirigami as Kirigami
import "components"

// App launcher (Meta). A clear liquid-glass card after the "Liquid glass" demo: KWin refracts the
// backdrop through the card (blur region), the demo's lit rim and drop shadow are drawn here,
// text is white with the demo's soft shadow so it stays readable on bright wallpapers.
Window {
    id: w
    title: "linPixel launcher"
    color: "transparent"
    visible: false

    readonly property real s: Theme.s
    property bool shown: false
    property real grow: shown ? 1 : 0
    Behavior on grow { NumberAnimation { duration: Theme.dur(w.shown ? 300 : 150); easing.type: w.shown ? Easing.OutQuint : Easing.InCubic } }
    onGrowChanged: {
        if (grow === 0 && !shown) { visible = false; Shell.setLayerBlur(w, [], 0, false) }
        updateBlur()
    }

    property string category: ""      // "" = all apps
    property string query: ""
    readonly property var results: { Apps.all; Apps.recent; return Apps.filter(query, category) }
    readonly property var recentApps: { Apps.all; Apps.recent; return Apps.filter("", "recent").slice(0, 7) }
    readonly property bool showRecent: query === "" && category === "" && recentApps.length > 0

    function toggle() { shown ? close() : open() }
    function open() {
        query = ""; search.text = ""; category = ""; grid.currentIndex = 0
        visible = true; shown = true
        requestActivate(); search.forceActiveFocus()
    }
    function close() { shown = false }
    function launch(app) { if (!app) return; Apps.launch(app.id); close() }

    Component.onCompleted: Shell.attachLauncher(w)
    // The first request creates this window (Main.qml's Loader opens it); ignore that same request here.
    readonly property double born: Date.now()
    Connections { target: Shell; function onLauncherRequested() { if (Date.now() - w.born > 400) w.toggle() } }
    onActiveChanged: if (!active && shown) close()

    // ---------------------------------------------------------------- glass geometry
    readonly property real cardW: Math.min(780 * s, width - 60 * s)
    readonly property real cardH: Math.min(560 * s, height - 80 * s)
    readonly property real radius: 40 * s
    function updateBlur() {
        if (!visible || grow <= 0.02) { Shell.setLayerBlur(w, [], 0, false); return }
        Shell.setLayerBlur(w, [{ x: card.x, y: card.y, width: card.width, height: card.height, radius: card.radius }], card.radius, false)
    }

    // Click anywhere outside the card to close.
    MouseArea { anchors.fill: parent; onClicked: w.close() }

    // The demo's shadow: 16px down, 60px soft, 28%.
    ShaderEffect {
        anchors.fill: parent
        property vector2d itemSize: Qt.vector2d(width, height)
        property vector4d box: Qt.vector4d(card.x, card.y, card.width, card.height)
        property real radius: card.radius
        property real offsetY: 16 * w.s
        property real spread: 60 * w.s
        property real strength: 0.28
        opacity: w.grow
        fragmentShader: "qrc:/qml/shaders/glassshadow.frag.qsb"
    }

    Item {
        id: card
        readonly property real k: 0.94 + 0.06 * w.grow
        width: Math.round(w.cardW * k)
        height: Math.round(w.cardH * k)
        x: Math.round((w.width - width) / 2)
        y: Math.round((w.height - height) / 2 + (1 - w.grow) * 14 * w.s)
        readonly property real radius: w.radius * k
        opacity: Math.min(1, w.grow * 1.6)
        onXChanged: Qt.callLater(w.updateBlur)
        onYChanged: Qt.callLater(w.updateBlur)
        onWidthChanged: Qt.callLater(w.updateBlur)
        onHeightChanged: Qt.callLater(w.updateBlur)

        MouseArea { anchors.fill: parent }   // clicks on the card don't close it

        // Liquid-glass light: rim lit from the top-left, bevel glow (same shader as the notch).
        ShaderEffect {
            anchors.fill: parent
            property vector2d itemSize: Qt.vector2d(width, height)
            property real radius: card.radius
            property real flatTop: 0
            property real strength: 0.9
            property real bevel: 36 * w.s
            fragmentShader: "qrc:/qml/shaders/glassrim.frag.qsb"
        }

        // Everything inside gets the demo's text shadow (0 1px 14px rgba(0,0,0,.55)).
        Item {
            id: content
            anchors.fill: parent
            anchors.margins: 22 * w.s
            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: Qt.rgba(0, 0, 0, 0.55)
                shadowBlur: 0.55
                shadowVerticalOffset: 1
                shadowHorizontalOffset: 0
            }

            // ---------------------------------------------------------------- search
            Item {
                id: searchRow
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: 46 * w.s
                Kirigami.Icon {
                    id: glass
                    anchors { left: parent.left; leftMargin: 6 * w.s; verticalCenter: parent.verticalCenter }
                    width: 22 * w.s; height: width
                    source: "edit-find"
                    isMask: true
                    color: Qt.rgba(1, 1, 1, 0.72)
                }
                TextInput {
                    id: search
                    anchors { left: glass.right; leftMargin: 12 * w.s; right: parent.right; verticalCenter: parent.verticalCenter }
                    color: "#ffffff"
                    selectionColor: Qt.rgba(1, 1, 1, 0.3)
                    font { family: Theme.font; pixelSize: 24 * w.s; weight: Font.DemiBold; letterSpacing: -0.4 * w.s }
                    clip: true
                    onTextChanged: { w.query = text; grid.currentIndex = 0 }
                    Text {
                        anchors.fill: parent
                        visible: search.text === ""
                        text: "Search apps"
                        color: Qt.rgba(1, 1, 1, 0.72)
                        font: search.font
                        verticalAlignment: Text.AlignVCenter
                    }
                    Keys.onPressed: (e) => {
                        const cols = Math.max(1, Math.floor(grid.width / grid.cellWidth))
                        if (e.key === Qt.Key_Escape) { if (search.text !== "") search.text = ""; else w.close(); e.accepted = true }
                        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { w.launch(w.results[grid.currentIndex]); e.accepted = true }
                        else if (e.key === Qt.Key_Down) { grid.currentIndex = Math.min(grid.count - 1, grid.currentIndex + cols); e.accepted = true }
                        else if (e.key === Qt.Key_Up) { grid.currentIndex = Math.max(0, grid.currentIndex - cols); e.accepted = true }
                        else if (e.key === Qt.Key_Right && search.cursorPosition === search.text.length) { grid.currentIndex = Math.min(grid.count - 1, grid.currentIndex + 1); e.accepted = true }
                        else if (e.key === Qt.Key_Left && search.cursorPosition === search.text.length && grid.currentIndex > 0) { grid.currentIndex -= 1; e.accepted = true }
                        else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) {
                            const list = [""].concat(Apps.categories)
                            const i = list.indexOf(w.category)
                            const ni = (i + (e.key === Qt.Key_Tab ? 1 : list.length - 1)) % list.length
                            w.category = list[ni]
                            chips.positionViewAtIndex(ni, ListView.Contain)
                            grid.currentIndex = 0; e.accepted = true
                        }
                    }
                }
            }

            // ---------------------------------------------------------------- category chips (.seg)
            Rectangle {
                id: seg
                anchors { top: searchRow.bottom; topMargin: 12 * w.s; horizontalCenter: parent.horizontalCenter }
                width: Math.min(parent.width, chips.contentWidth + 8 * w.s)
                height: 40 * w.s
                radius: height / 2
                color: Qt.rgba(10 / 255, 10 / 255, 14 / 255, 0.42)
                visible: w.query === ""
                ListView {
                    id: chips
                    layer.enabled: !(atXBeginning && atXEnd)
                    layer.effect: ShaderEffect { property vector4d edges: Qt.vector4d(chips.atXBeginning ? 0 : 0.07, chips.atXEnd ? 0 : 0.10, 0, 0); fragmentShader: "qrc:/qml/shaders/fade.frag.qsb" }
                    anchors { fill: parent; margins: 4 * w.s }
                    orientation: ListView.Horizontal
                    spacing: 4 * w.s
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: [""].concat(Apps.categories)
                    delegate: Rectangle {
                        required property string modelData
                        required property int index
                        readonly property bool on: w.category === modelData
                        height: chips.height
                        width: label.implicitWidth + 32 * w.s
                        radius: height / 2
                        color: on ? Qt.rgba(1, 1, 1, 0.92) : chipHover.hovered ? Qt.rgba(1, 1, 1, 0.12) : "transparent"
                        Behavior on color { ColorAnimation { duration: 140 } }
                        Text {
                            id: label
                            anchors.centerIn: parent
                            text: modelData === "" ? "All apps" : modelData
                            color: parent.on ? "#111111" : "#ffffff"
                            font { family: Theme.font; pixelSize: 14 * w.s; weight: Font.DemiBold }
                        }
                        HoverHandler { id: chipHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: { w.category = modelData; grid.currentIndex = 0; chips.positionViewAtIndex(index, ListView.Contain); search.forceActiveFocus() } }
                    }
                }
            }

            // ---------------------------------------------------------------- recent strip
            Item {
                id: recentBox
                anchors { left: parent.left; right: parent.right; top: seg.visible ? seg.bottom : searchRow.bottom; topMargin: 16 * w.s }
                height: w.showRecent ? recentLabel.height + 8 * w.s + 92 * w.s : 0
                visible: w.showRecent
                Text {
                    id: recentLabel
                    text: "Recent"
                    color: Qt.rgba(1, 1, 1, 0.72)
                    font { family: Theme.font; pixelSize: 13 * w.s; weight: Font.DemiBold }
                    x: 8 * w.s
                }
                Text {
                    anchors { top: parent.bottom; topMargin: 4 * w.s }
                    x: 8 * w.s
                    text: "All apps"
                    color: Qt.rgba(1, 1, 1, 0.72)
                    font: recentLabel.font
                }
                Row {
                    anchors { top: recentLabel.bottom; topMargin: 8 * w.s; horizontalCenter: parent.horizontalCenter }
                    Repeater {
                        model: w.recentApps
                        delegate: AppTile { required property var modelData; app: modelData; width: grid.cellWidth; height: 92 * w.s }
                    }
                }
            }

            // ---------------------------------------------------------------- grid
            GridView {
                id: grid
                layer.enabled: !(atYBeginning && atYEnd)
                layer.effect: ShaderEffect { property vector4d edges: Qt.vector4d(0, 0, grid.atYBeginning ? 0 : 0.06, grid.atYEnd ? 0 : 0.12); fragmentShader: "qrc:/qml/shaders/fade.frag.qsb" }
                anchors { left: parent.left; right: parent.right; top: recentBox.visible ? recentBox.bottom : (seg.visible ? seg.bottom : searchRow.bottom); topMargin: (recentBox.visible ? 26 : 12) * w.s; bottom: parent.bottom }
                clip: true
                cellWidth: Math.floor(width / Math.max(4, Math.round(width / (112 * w.s))))
                cellHeight: 104 * w.s
                boundsBehavior: Flickable.StopAtBounds
                model: w.results
                currentIndex: 0
                highlightFollowsCurrentItem: true
                highlightMoveDuration: 120
                keyNavigationEnabled: false
                delegate: AppTile {
                    required property var modelData
                    required property int index
                    app: modelData
                    width: grid.cellWidth; height: grid.cellHeight
                    current: index === grid.currentIndex && (w.query !== "" || grid.keyMoved)
                }
                property bool keyMoved: false
                onCurrentIndexChanged: keyMoved = currentIndex !== 0
                Text {
                    anchors.centerIn: parent
                    visible: grid.count === 0
                    text: w.query !== "" ? "No apps match “" + w.query + "”" : "No apps"
                    color: Qt.rgba(1, 1, 1, 0.72)
                    font { family: Theme.font; pixelSize: 15 * w.s }
                }
            }
        }
    }

    component AppTile: Item {
        id: tile
        property var app
        property bool current: false
        Rectangle {
            anchors { fill: parent; margins: 4 * w.s }
            radius: 18 * w.s
            color: tile.current ? Qt.rgba(1, 1, 1, 0.20) : tileHover.hovered ? Qt.rgba(1, 1, 1, 0.12) : "transparent"
            border.width: tile.current ? 1 : 0
            border.color: Qt.rgba(1, 1, 1, 0.35)
            Behavior on color { ColorAnimation { duration: 120 } }
        }
        Kirigami_Icon {
            id: icon
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 12 * w.s }
            width: 48 * w.s; height: width
            name: tile.app ? (tile.app.icon || "application-x-executable") : ""
            scale: tilePress.pressed ? 0.9 : tileHover.hovered ? 1.06 : 1
            Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
        }
        Text {
            anchors { top: icon.bottom; topMargin: 8 * w.s; left: parent.left; right: parent.right; leftMargin: 6 * w.s; rightMargin: 6 * w.s }
            text: tile.app ? tile.app.name : ""
            color: "#ffffff"
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            font { family: Theme.font; pixelSize: 13 * w.s; weight: Font.Medium }
        }
        HoverHandler { id: tileHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { id: tilePress; onTapped: w.launch(tile.app) }
    }
}
