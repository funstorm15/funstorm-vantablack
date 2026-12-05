import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.taskmanager as TaskManager

// Every open window you can't see right now: windows on other desktops (with a desktop-number
// badge), minimized windows, and windows mostly covered by windows stacked above them. The
// active window and windows you can see are left out.
// Click: bring to front (KWin switches to the window's desktop). Middle click: close.
// Never grows into the notch; windows that don't fit go into a "+N" menu.
// Shrinks to zero width when nothing is listed (Panel Colorizer then hides its bubble too).
PlasmoidItem {
    id: root
    preferredRepresentation: fullRepresentation
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    readonly property int iconSize: 20
    readonly property int cellSize: 28
    readonly property int cellSpacing: 2
    // Stop this many px right of the screen centre: covers the collapsed notch and its wider peeks.
    readonly property int notchReserve: 200
    readonly property int maxCells: {
        var g = Plasmoid.containment.screenGeometry
        var room = (g ? g.width / 2 : 640) - notchReserve - 24
        return Math.max(3, Math.floor((room + cellSpacing) / (cellSize + cellSpacing)))
    }
    // A window counts as "seen" when at least this much of it is visible on screen.
    readonly property real seenFraction: 0.40

    property var listed: []         // rows to show, sorted: this desktop first, then desktop 1, 2...
    readonly property bool overflow: listed.length > maxCells
    readonly property var cells: overflow ? listed.slice(0, maxCells - 1) : listed
    readonly property var overflowRows: overflow ? listed.slice(maxCells - 1) : []

    TaskManager.VirtualDesktopInfo { id: vdi }
    TaskManager.ActivityInfo { id: activityInfo }

    TaskManager.TasksModel {
        id: tasksModel
        groupMode: TaskManager.TasksModel.GroupDisabled
        sortMode: TaskManager.TasksModel.SortVirtualDesktop
        filterByVirtualDesktop: false
        filterByActivity: true
        activity: activityInfo.currentActivity
        filterByScreen: true
        screenGeometry: Plasmoid.containment.screenGeometry

        onDataChanged: recompute.restart()
        onRowsInserted: recompute.restart()
        onRowsRemoved: recompute.restart()
        onModelReset: recompute.restart()
        onCountChanged: recompute.restart()
    }
    Connections { target: vdi; function onCurrentDesktopChanged() { recompute.restart() } }

    Timer {
        id: recompute
        interval: 120
        // Only swap the list when it really changed: a new array re-creates every icon (a flash),
        // and the tasks model reports data changes all the time (titles, geometry, progress).
        onTriggered: {
            var next = root.computeListed()
            if (JSON.stringify(next) !== JSON.stringify(root.listed)) root.listed = next
        }
    }
    Component.onCompleted: recompute.restart()

    function role(row, r) {
        return tasksModel.data(tasksModel.makeModelIndex(row), r)
    }
    // 1-based number of the window's desktop (0 = on all desktops / unknown).
    function desktopNumber(row) {
        if (role(row, TaskManager.AbstractTasksModel.IsOnAllVirtualDesktops)) return 0
        var ds = role(row, TaskManager.AbstractTasksModel.VirtualDesktops) || []
        return ds.length ? vdi.desktopIds.indexOf(ds[0]) + 1 : 0
    }
    function onCurrentDesktop(row) {
        if (role(row, TaskManager.AbstractTasksModel.IsOnAllVirtualDesktops)) return true
        var ds = role(row, TaskManager.AbstractTasksModel.VirtualDesktops) || []
        return ds.indexOf(vdi.currentDesktop) >= 0
    }

    function computeListed() {
        var R = TaskManager.AbstractTasksModel
        var n = tasksModel.count
        var info = []
        for (var i = 0; i < n; ++i) {
            info.push({
                row: i,
                window: role(i, R.IsWindow),
                active: role(i, R.IsActive),
                minimized: role(i, R.IsMinimized),
                geo: role(i, R.Geometry),
                stack: role(i, R.StackingOrder),
                here: onCurrentDesktop(i),
                desk: desktopNumber(i)
            })
        }
        var scr = Plasmoid.containment.screenGeometry
        var out = []
        for (var a = 0; a < n; ++a) {
            var w = info[a]
            if (!w.window) continue
            if (!w.here || w.minimized) { out.push(w); continue }
            if (w.active || !w.geo || w.geo.width <= 0 || w.geo.height <= 0) continue
            // Sample the window on a grid against every visible window stacked above it.
            var above = []
            for (var b = 0; b < n; ++b) {
                var o = info[b]
                if (b !== a && o.window && o.here && !o.minimized && o.geo && o.stack > w.stack) above.push(o.geo)
            }
            var cols = 16, rows = 10, seen = 0, total = 0
            for (var r = 0; r < rows; ++r) {
                var y = w.geo.y + (r + 0.5) * w.geo.height / rows
                for (var c = 0; c < cols; ++c) {
                    var x = w.geo.x + (c + 0.5) * w.geo.width / cols
                    if (scr && (x < scr.x || y < scr.y || x >= scr.x + scr.width || y >= scr.y + scr.height)) continue
                    total++
                    var hit = false
                    for (var k = 0; k < above.length && !hit; ++k) {
                        var g = above[k]
                        hit = x >= g.x && y >= g.y && x < g.x + g.width && y < g.y + g.height
                    }
                    if (!hit) seen++
                }
            }
            if (total === 0 || seen / total < root.seenFraction) out.push(w)
        }
        out.sort(function(p, q) { return (p.here ? 0 : p.desk) - (q.here ? 0 : q.desk) || p.row - q.row })
        return out.map(function(w) { return { row: w.row, here: w.here, desk: w.desk } })
    }

    fullRepresentation: Item {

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
        readonly property int count: root.cells.length + (root.overflow ? 1 : 0)
        Layout.preferredWidth: count > 0 ? count * root.cellSize + (count - 1) * root.cellSpacing + 12 : 0
        Layout.minimumWidth: Layout.preferredWidth
        Layout.maximumWidth: Layout.preferredWidth
        Layout.fillHeight: true
        Behavior on Layout.preferredWidth { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        // no clip: the rim is drawn around the colorizer bubble, outside this item

        Row {
            anchors.centerIn: parent
            spacing: root.cellSpacing

            Repeater {
                model: root.cells
                delegate: MouseArea {
                    id: cell
                    required property var modelData
                    readonly property int row: modelData.row
                    readonly property bool minimized: root.role(row, TaskManager.AbstractTasksModel.IsMinimized) === true
                    width: root.cellSize
                    height: root.cellSize
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: function(mouse) {
                        var idx = tasksModel.makeModelIndex(row)
                        if (mouse.button === Qt.MiddleButton) tasksModel.requestClose(idx)
                        else tasksModel.requestActivate(idx)
                    }

                    PlasmaCore.ToolTipArea {
                        anchors.fill: parent
                        mainText: root.role(cell.row, Qt.DisplayRole) || ""
                        subText: !cell.modelData.here ? "Desktop " + cell.modelData.desk + (cell.minimized ? " · minimized" : "")
                               : cell.minimized ? "Minimized" : "Behind other windows"
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: height / 2
                        color: Qt.rgba(1, 1, 1, cell.containsMouse ? 0.16 : 0)
                        border.width: cell.containsMouse ? 1 : 0
                        border.color: Qt.rgba(1, 1, 1, 0.30)
                        Behavior on color { ColorAnimation { duration: 140 } }
                    }

                    Kirigami.Icon {
                        anchors.centerIn: parent
                        width: root.iconSize
                        height: root.iconSize
                        source: root.role(cell.row, Qt.DecorationRole)
                        opacity: cell.minimized ? 0.75 : 1.0
                        scale: cell.containsMouse ? 1.10 : 1.0
                        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }
                    }

                    // window on another desktop: its desktop number in a small badge
                    Rectangle {
                        visible: !cell.modelData.here && cell.modelData.desk > 0
                        anchors.right: parent.right; anchors.top: parent.top
                        anchors.rightMargin: -1; anchors.topMargin: -1
                        width: 12; height: 12; radius: 6
                        color: Qt.rgba(0.06, 0.07, 0.10, 0.80)
                        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.35)
                        Text {
                            anchors.centerIn: parent
                            text: cell.modelData.desk
                            color: "white"
                            font.pixelSize: 8; font.weight: Font.DemiBold
                        }
                    }

                    // minimized: a small dot underneath
                    Rectangle {
                        visible: cell.minimized
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        width: 4; height: 4; radius: 2
                        color: Qt.rgba(1, 1, 1, 0.65)
                    }
                }
            }

            // "+N": windows that don't fit before the notch. Click for a menu of them.
            MouseArea {
                id: more
                visible: root.overflow
                width: root.cellSize
                height: root.cellSize
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: overflowMenu.popup(more, 0, more.height + 6)
                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: Qt.rgba(1, 1, 1, more.containsMouse ? 0.22 : 0.10)
                    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.28)
                    Behavior on color { ColorAnimation { duration: 140 } }
                }
                Text {
                    anchors.centerIn: parent
                    text: "+" + root.overflowRows.length
                    color: "white"
                    font.pixelSize: 10; font.weight: Font.DemiBold
                }
                QQC2.Menu {
                    id: overflowMenu
                    Instantiator {
                        model: root.overflowRows
                        delegate: QQC2.MenuItem {
                            required property var modelData
                            text: (root.role(modelData.row, Qt.DisplayRole) || "")
                                  + (modelData.here ? "" : "  ·  Desktop " + modelData.desk)
                            icon.name: root.role(modelData.row, TaskManager.AbstractTasksModel.AppId) || ""
                            onTriggered: tasksModel.requestActivate(tasksModel.makeModelIndex(modelData.row))
                        }
                        onObjectAdded: (i, o) => overflowMenu.insertItem(i, o)
                        onObjectRemoved: (i, o) => overflowMenu.removeItem(o)
                    }
                }
            }
        }
    }
}
