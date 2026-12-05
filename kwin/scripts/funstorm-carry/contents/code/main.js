// Carry windows between virtual desktops.
//  - Meta+Shift+N: send the active window to desktop N and follow it there.
//  - While dragging a window, Alt+1..5 / Alt+Tab switch desktop and the window comes along
//    (handled by the cube effect, cubeswitch, which switches plainly during a drag); the
//    follow() below makes sure the dragged window lands on whatever desktop is shown,
//    whoever switched it (a shortcut, a screen edge, the desktop widget).
function carry(n) {
    const desktops = workspace.desktops;
    if (n < 1 || n > desktops.length) return;
    const w = workspace.activeWindow;
    const target = desktops[n - 1];
    if (w && !w.specialWindow && w.normalWindow) {
        if (!w.onAllDesktops) w.desktops = [target];
        workspace.currentDesktop = target;
        workspace.activeWindow = w;          // keep it focused on the new desktop
    } else {
        workspace.currentDesktop = target;
    }
}
for (let i = 1; i <= 9; i++) {
    registerShortcut("Carry Window to Desktop " + i, "Carry window to desktop " + i,
                     "Meta+Shift+" + i, function () { carry(i); });
}

let dragged = null;
function watch(w) {
    if (!w || !w.normalWindow) return;
    w.interactiveMoveResizeStarted.connect(function () { if (!w.resize) dragged = w; });
    w.interactiveMoveResizeFinished.connect(function () { if (dragged === w) dragged = null; });
}
workspace.windowList().forEach(watch);
workspace.windowAdded.connect(watch);
workspace.currentDesktopChanged.connect(function () {
    const w = dragged;
    if (!w || w.onAllDesktops) return;
    const cur = workspace.currentDesktop;
    if (!w.desktops.some(function (d) { return d.id === cur.id; })) w.desktops = [cur];
});
