pragma Singleton
import QtQuick
import Linpixel

// Shared notch state that tabs and cards can read and drive: open/close, the active tab,
// holds that keep the panel open, the transient "peek" and the focus timer.
QtObject {
    id: notch

    property bool expanded: false
    property string tab: "home"
    property int holds: 0
    property var peek: null

    readonly property var tabInfo: ({
        home:          { title: "Home",          icon: "go-home" },
        controls:      { title: "Controls",      icon: "adjustlevels" },
        media:         { title: "Media",         icon: "view-media-track" },
        clipboard:     { title: "Clipboard",     icon: "edit-paste" },
        files:         { title: "Files",         icon: "folder" },
        agents:        { title: "Agents",        icon: "utilities-terminal-symbolic" },
        notifications: { title: "Notifications", icon: "notifications" }
    })
    readonly property var allTabs: ["home", "controls", "media", "clipboard", "files", "agents", "notifications"]
    readonly property var tabs: {
        var list = (Config.tabs || []).filter(t => tabInfo[t] !== undefined)
        return list.length ? list : ["home"]
    }

    signal openRequested(string tab, bool keyboard)
    signal closeRequested()
    signal settingsRequested(string page)
    signal lyricsRequested()

    function open(t) { openRequested(t || "", false) }
    function close() { closeRequested() }
    function settings(page) { settingsRequested(page || "") }
    function hold() { holds++ }
    function release() { holds = Math.max(0, holds - 1) }

    // Frost items (components/Frost.qml) marking surfaces that get frosted glass behind them.
    // cardsMoved fires when one appears, goes or changes geometry, so the frost region follows.
    property var cards: []
    signal cardsMoved()
    function addCard(c) { cards = cards.concat([c]); cardsMoved() }
    function removeCard(c) { cards = cards.filter(x => x !== c); cardsMoved() }

    // While the panel is open there is no room for a peek; volume and other levels show as a
    // small bubble inside the panel instead (hud), so the change is always visible.
    property var hud: null
    property Timer hudTimer: Timer { interval: 1600; onTriggered: notch.hud = null }
    function showPeek(p) {
        if (expanded) {
            if (p.kind === "volume" || p.kind === "level") { hud = p; hudTimer.restart() }
            return
        }
        peek = p
        peekTimer.interval = (p.seconds || Config.peekSeconds || 4) * 1000
        peekTimer.restart()
    }
    property Timer peekTimer: Timer { onTriggered: notch.peek = null }

    // ---- focus timer
    property int timerTotal: 25 * 60
    property double timerEnd: 0      // epoch ms while running
    property int timerLeft: 0        // seconds left while paused
    property bool timerRunning: false
    property bool timerActive: timerRunning || timerLeft > 0
    property int timerNow: 0         // seconds left, ticks while running
    signal timerFinished()

    function startTimer(minutes) {
        timerTotal = Math.round(minutes * 60)
        timerEnd = Date.now() + timerTotal * 1000
        timerLeft = 0
        timerRunning = true
        timerNow = timerTotal
        Config.timerMinutes = minutes
    }
    function pauseTimer() {
        if (!timerRunning) return
        timerLeft = Math.max(1, Math.round((timerEnd - Date.now()) / 1000))
        timerRunning = false
        timerNow = timerLeft
    }
    function resumeTimer() {
        if (timerRunning || timerLeft <= 0) return
        timerEnd = Date.now() + timerLeft * 1000
        timerLeft = 0
        timerRunning = true
    }
    function stopTimer() { timerRunning = false; timerLeft = 0; timerNow = 0 }
    function addMinute() {
        if (timerRunning) { timerEnd += 60000; timerTotal += 60 }
        else if (timerLeft > 0) { timerLeft += 60; timerTotal += 60; timerNow = timerLeft }
    }
    function timerText(sec) {
        var m = Math.floor(sec / 60), s = sec % 60
        return (m >= 60 ? Math.floor(m / 60) + ":" + String(m % 60).padStart(2, "0") : m) + ":" + String(s).padStart(2, "0")
    }
    property Timer ticker: Timer {
        interval: 1000
        repeat: true
        running: notch.timerRunning
        triggeredOnStart: true
        onTriggered: {
            var left = Math.max(0, Math.round((notch.timerEnd - Date.now()) / 1000))
            notch.timerNow = left
            if (left <= 0) { notch.timerRunning = false; notch.timerFinished() }
        }
    }
}
