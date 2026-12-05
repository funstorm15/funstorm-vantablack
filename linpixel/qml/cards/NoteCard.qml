import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Linpixel
import "../components"
import ".."

// One quick note, saved as you type (plain text in ~/.local/share/linpixel/note.txt).
Card {
    id: card
    title: "Note"
    property bool saved: true
    Text {
        anchors { right: parent.right; top: parent.top; rightMargin: Theme.pad * 0.85; topMargin: Theme.pad * 0.7 }
        parent: card
        text: card.saved ? (edit.text.trim() === "" ? "" : edit.text.trim().split(/\s+/).length + " words") : "Saving…"
        color: Theme.faint
        font.pixelSize: Theme.fontSmall
    }
    ScrollView {
        anchors.fill: parent
        clip: true
        TextArea {
            id: edit
            text: Shell.readFile("note.txt")
            placeholderText: "Jot something down…"
            placeholderTextColor: Theme.faint
            color: Theme.text
            selectionColor: Theme.accent
            selectedTextColor: Theme.onAccent
            font.pixelSize: Theme.fontBody
            wrapMode: TextEdit.Wrap
            background: null
            padding: 0
            onTextChanged: { card.saved = false; saveTimer.restart() }
        }
    }
    Timer { id: saveTimer; interval: 500; onTriggered: { Shell.writeFile("note.txt", edit.text); card.saved = true } }
}
