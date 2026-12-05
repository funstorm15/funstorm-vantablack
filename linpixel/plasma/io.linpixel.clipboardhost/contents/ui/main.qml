import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.private.clipboard as Private

// An invisible panel widget. KDE's clipboard (Klipper, with its Super+V popup) only runs while
// something in plasmashell loads it; normally that is the clipboard icon in the system tray.
// This loads the same engine with a zero-size representation, so nothing shows in the panel.
PlasmoidItem {
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: compactRepresentation
    compactRepresentation: Item {
        Layout.minimumWidth: 0
        Layout.preferredWidth: 0
        Layout.maximumWidth: 0
        Layout.minimumHeight: 0
        Layout.preferredHeight: 0
        Layout.maximumHeight: 0
    }

    // Creating these starts Klipper (history, global shortcuts, the popup at the mouse).
    Private.HistoryModel { id: history }
    Private.KlipperInterface { id: klipper }
}
