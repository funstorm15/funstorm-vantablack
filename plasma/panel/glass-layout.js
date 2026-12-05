// Glass split panels: a bubble on the left (workspaces; the AppGrid menu is kept but hidden and has
// no shortcut, since a shortcut would leave the hiding panel stuck open) and one on the right (hidden windows). Both hide when a window covers them.
// `glassLeft` / `glassRight` (Panel Colorizer settings) are prepended by install.sh.
panels().forEach(function (old) { old.remove(); });

function bubble(align) {
    var p = new Panel;
    p.location = "top";
    p.floating = false;
    p.lengthMode = "fit";
    p.alignment = align;
    p.height = 34;
    p.hiding = "dodgewindows";
    return p;
}

// Panel Colorizer ties its per-widget presets to widget ids, which are new on every install.
function colorize(p, settings, presets, hidden, skipped) {
    settings.configurationOverrides.associations = presets.map(function (x) {
        return { id: x[0].id, name: x[0].type, presets: [x[1]] };
    });
    var c = p.addWidget("luisbocanegra.panel.colorizer");
    c.currentConfigGroup = ["General"];
    c.writeConfig("hideWidget", true);
    c.writeConfig("isEnabled", true);
    c.writeConfig("blacklistSpacers", true);
    c.writeConfig("animatePropertyChanges", true);
    c.writeConfig("animationDuration", 180);
    c.writeConfig("hiddenWidgets", JSON.stringify({ widgets: hidden.map(function (w) {
        return { name: w.type, id: w.id, hide: true }; }) }));
    c.writeConfig("blacklistedWidgets", JSON.stringify({ widgets: skipped.map(function (w) {
        return { id: w.id, name: w.type, blacklisted: true }; }) }));
    c.writeConfig("globalSettings", JSON.stringify(settings));
}

var left = bubble("left");
var menu = left.addWidget("dev.xarbit.appgrid");
menu.currentConfigGroup = ["General"];
menu.writeConfig("useCustomButtonImage", true);
menu.writeConfig("customButtonImage", "file://@MENU_ICON@");
menu.writeConfig("startWithFavorites", true);
menu.writeConfig("enableBlur", true);
menu.writeConfig("themeBackgroundCornerRadius", 28);
left.addWidget("funstorm.workspaces");
var presetsL = [[menu, "NoBubble"]], skipped = [];
if (knownWidgetTypes.indexOf("io.linpixel.clipboardhost") >= 0) {     // linPixel's clipboard helper
    var clip = left.addWidget("io.linpixel.clipboardhost");
    presetsL.push([clip, "NoBubble"]);
    skipped.push(clip);
}
colorize(left, glassLeft, presetsL, [menu], skipped);

var right = bubble("right");
var hiddenWins = right.addWidget("funstorm.hiddenwindows");
colorize(right, glassRight, [[hiddenWins, "MinimizedBubble"]], [], []);
