// Burn-It Plasma 6 KWin Script — routes Burn-It windows onto a dedicated virtual desktop.
//
// Target desktop (1-based) comes from kwinrc [Script-burnit-router] TargetDesktop,
// written by `burnit kwin-install` from general.target_virtual_desktop (default 6).
// Sessions started with `--here` tag their windows "burnit-here" / "[Burn-It-here:"
// and are left on the current desktop.

const TARGET_DESKTOP_INDEX = Math.max(0, (readConfig("TargetDesktop", 6) | 0) - 1);

function isRoutedBurnItWindow(win) {
    if (!win) return false;
    const cls = (win.resourceClass || "").toString().toLowerCase();
    const name = (win.resourceName || "").toString().toLowerCase();
    const caption = (win.caption || "").toString();

    if (cls.indexOf("burnit-here") !== -1 || name.indexOf("burnit-here") !== -1) {
        return false;
    }
    return (
        cls.indexOf("burnit") !== -1 ||
        name.indexOf("burnit") !== -1 ||
        caption.indexOf("[Burn-It:") !== -1
    );
}

function routeWindow(win) {
    if (!isRoutedBurnItWindow(win)) return;
    const desktops = workspace.desktops;
    if (!desktops || desktops.length <= TARGET_DESKTOP_INDEX) {
        return;
    }
    const targetDesktop = desktops[TARGET_DESKTOP_INDEX];
    if (targetDesktop && !(win.desktops.length === 1 && win.desktops[0] === targetDesktop)) {
        win.desktops = [targetDesktop];
    }
}

workspace.windowAdded.connect(function (win) {
    routeWindow(win);
    if (win && win.captionChanged) {
        win.captionChanged.connect(function () {
            routeWindow(win);
        });
    }
});

// Route any existing matching windows when the script loads
workspace.windowList().forEach(routeWindow);
