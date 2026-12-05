import QtQuick
import QtQuick.Layouts
import Linpixel
import "../cards"
import ".."

// Two even rows: now playing + today's weather, system rings + timer.
GridLayout {
    columns: 3
    rowSpacing: Theme.gap
    columnSpacing: Theme.gap
    NowPlayingCard { Layout.columnSpan: 2; Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredWidth: 2; Layout.preferredHeight: 1 }
    WeatherCard { Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredWidth: 1; Layout.preferredHeight: 1 }
    SystemCard { Layout.columnSpan: 2; Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredWidth: 2; Layout.preferredHeight: 1 }
    TimerCard { Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredWidth: 1; Layout.preferredHeight: 1 }
}
