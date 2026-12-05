import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import Linpixel

Kirigami.FormLayout {
    Label { Kirigami.FormData.label: "Current place:"; text: Weather.city || "Not set" }
    TextField {
        id: q
        Kirigami.FormData.label: "Find a city:"
        Layout.preferredWidth: 300
        placeholderText: "Type a city name"
        onTextChanged: searchDelay.restart()
        Timer { id: searchDelay; interval: 400; onTriggered: Weather.searchPlace(q.text) }
    }
    ColumnLayout {
        visible: Weather.searchResults.length > 0
        Repeater {
            model: Weather.searchResults
            Button {
                text: modelData.name + (modelData.detail ? ", " + modelData.detail : "")
                flat: true
                icon.name: "mark-location"
                onClicked: { Weather.choosePlace(modelData); q.text = "" }
            }
        }
    }
    ComboBox {
        Kirigami.FormData.label: "Units:"
        model: ["Celsius, m/s", "Fahrenheit, mph"]
        currentIndex: Config.weatherUnit === "fahrenheit" ? 1 : 0
        onActivated: (i) => Config.weatherUnit = i === 1 ? "fahrenheit" : "celsius"
    }
    Label { text: "Forecasts come from open-meteo.com (no account needed)."; opacity: 0.7 }
}
