import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import Linpixel

Kirigami.FormLayout {
    CheckBox { Kirigami.FormData.label: "Lyrics:"; text: "Fetch synced lyrics from LRCLIB"; checked: Config.lyricsEnabled; onToggled: { Config.lyricsEnabled = checked; Media.retryLyrics() } }
    Label { text: "Sends the artist and title of the playing track to lrclib.net. Results are cached."; opacity: 0.7; wrapMode: Text.Wrap; Layout.maximumWidth: 420 }
    TextField {
        Kirigami.FormData.label: "Ignore players:"
        Layout.preferredWidth: 320
        text: Config.ignoredPlayers.join(", ")
        placeholderText: "kdeconnect, chromium"
        onEditingFinished: Config.ignoredPlayers = text.split(",").map(s => s.trim()).filter(s => s)
    }
    Label { text: "Players whose name contains one of these words are left out."; opacity: 0.7 }
    Item { Kirigami.FormData.isSection: true }
    CheckBox { Kirigami.FormData.label: "Spotify ads:"; text: "Mute Spotify while an ad plays"; checked: Config.adMute; onToggled: Config.adMute = checked }
    CheckBox { text: "Play a soft waiting tune during the ad"; enabled: Config.adMute; checked: Config.adSound; onToggled: Config.adSound = checked }
    RowLayout {
        Kirigami.FormData.label: "Tune volume:"
        enabled: Config.adMute && Config.adSound
        Slider { Layout.preferredWidth: 200; from: 0.05; to: 1; value: Config.adSoundVolume; onMoved: Config.adSoundVolume = value }
        Label { text: Math.round(Config.adSoundVolume * 100) + "%" }
        Button { text: "Preview"; icon.name: "media-playback-start"; onClicked: AdMute.preview() }
    }
    TextField {
        Kirigami.FormData.label: "Custom tune:"
        Layout.preferredWidth: 320
        enabled: Config.adMute && Config.adSound
        text: Config.adSoundFile
        placeholderText: "Built-in tune (or a path to an audio file)"
        onEditingFinished: Config.adSoundFile = text.trim()
    }
    Label { text: AdMute.active ? "An ad is playing right now." : "Only Spotify's own audio is muted, and it comes back as soon as the ad ends."; opacity: 0.7; wrapMode: Text.Wrap; Layout.maximumWidth: 420 }
    Item { Kirigami.FormData.isSection: true }
    Label {
        Kirigami.FormData.label: "Players now:"
        text: Media.players.length ? Media.players.map(p => p.name + (p.playing ? " (playing)" : "")).join(", ") : "None"
    }
}
