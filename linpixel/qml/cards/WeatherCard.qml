import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Linpixel
import "../components"
import ".."

// Today only: the condition icon and the temperature below it.
Card {
    id: card
    hoverable: true

    Placeholder {
        anchors.centerIn: parent
        visible: Weather.state === "none"
        icon: "weather-few-clouds"
        actionText: "Choose city"
        onAction: Notch.settings("weather")
    }
    Placeholder {
        anchors.centerIn: parent
        visible: Weather.state === "error" || Weather.state === "loading"
        icon: Weather.state === "error" ? "network-disconnect" : "weather-none-available"
        message: Weather.state === "error" ? "Unavailable" : "Loading…"
    }
    Column {
        anchors.centerIn: parent
        visible: Weather.state === "ok"
        spacing: 2 * Theme.s
        IconGlyph {
            anchors.horizontalCenter: parent.horizontalCenter
            name: Weather.icon
            mask: false
            size: Math.min(card.contentItem.height * 0.55, 56 * Theme.s)
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Weather.temperature + "°"
            color: Theme.text
            font.pixelSize: Theme.fontBig
            font.weight: Font.Bold
        }
    }
    HoverHandler { id: hover }
    ToolTip.visible: hover.hovered && Weather.state === "ok"
    ToolTip.delay: 500
    ToolTip.text: Weather.description + (Weather.city !== "" ? " · " + Weather.city : "") + "\nFeels " + Weather.feelsLike + "° · " + Weather.wind
}
