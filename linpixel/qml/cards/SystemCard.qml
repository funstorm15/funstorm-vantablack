import QtQuick
import QtQuick.Layouts
import Linpixel
import "../components"
import ".."

// CPU, memory, battery (and GPU when there is one) as bold rings; red when critical.
Card {
    id: card
    readonly property int count: 3 + (Stats.gpu >= 0 ? 1 : 0) - (Stats.battery >= 0 ? 0 : 1)
    readonly property real diameter: Math.max(44 * Theme.s, Math.min(contentItem.height - 20 * Theme.s, contentItem.width / count - 12 * Theme.s))

    RowLayout {
        anchors.fill: parent
        spacing: 0
        Item { Layout.fillWidth: true }
        RingGauge {
            diameter: card.diameter
            value: Stats.cpu / 100
            centerText: Stats.cpu + "%"
            label: "CPU" + (Stats.temp > 0 ? " · " + Stats.temp + "°" : "")
            color: Stats.cpuCritical ? Theme.danger : Theme.accent
        }
        Item { Layout.fillWidth: true }
        RingGauge {
            diameter: card.diameter
            value: Stats.memPercent / 100
            centerText: Stats.memPercent + "%"
            label: "RAM · " + Stats.memText.split(" / ")[0]
            color: Stats.memCritical ? Theme.danger : Theme.accent
        }
        Item { Layout.fillWidth: true }
        RingGauge {
            visible: Stats.battery >= 0
            diameter: card.diameter
            value: Stats.battery / 100
            centerText: Stats.battery + "%"
            label: Stats.charging ? "Charging" : "Battery"
            color: Stats.batteryCritical ? Theme.danger : Stats.charging ? Theme.success : Theme.accent
        }
        Item { Layout.fillWidth: true; visible: Stats.battery >= 0 }
        RingGauge {
            visible: Stats.gpu >= 0
            diameter: card.diameter
            value: Stats.gpu / 100
            centerText: Stats.gpu + "%"
            label: "GPU" + (Stats.gpuTemp > 0 ? " · " + Stats.gpuTemp + "°" : "")
        }
        Item { Layout.fillWidth: true; visible: Stats.gpu >= 0 }
    }
}
