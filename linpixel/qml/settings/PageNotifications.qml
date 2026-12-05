import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import Linpixel

Kirigami.FormLayout {
    Label {
        Kirigami.FormData.label: "Status:"
        text: Notifications.mode === "server" ? "linPixel is the notification service (buttons like Reply work)"
            : Notifications.mode === "mirror" ? "Showing a copy of Plasma's notifications"
            : "Desktop notifications are not shown"
    }
    CheckBox {
        Kirigami.FormData.label: "Desktop:"
        enabled: Notifications.mode !== "server"
        text: "Show desktop notifications in the notch"
        checked: Config.mirrorDesktopNotifications; onToggled: Config.mirrorDesktopNotifications = checked
    }
    CheckBox {
        enabled: Notifications.mode === "mirror"
        text: "Only in the notch (hide Plasma's popups while linPixel runs)"
        checked: Config.notchOnly; onToggled: Config.notchOnly = checked
    }
    Label {
        text: "For full control, including action buttons such as Reply: System Tray Settings, Entries, set Notifications to Disabled. linPixel then becomes the notification service by itself."
        wrapMode: Text.Wrap; Layout.maximumWidth: 460; opacity: 0.7
    }
    TextField {
        Kirigami.FormData.label: "Muted apps:"
        Layout.preferredWidth: 320
        text: Config.mutedApps.join(", ")
        placeholderText: "None"
        onEditingFinished: Config.mutedApps = text.split(",").map(s => s.trim()).filter(s => s)
    }
    Item { Kirigami.FormData.isSection: true; Kirigami.FormData.label: "From scripts" }
    TextArea {
        Kirigami.FormData.label: "Command line:"
        Layout.preferredWidth: 460
        readOnly: true
        font.family: "monospace"
        wrapMode: Text.Wrap
        text: "linpixel notify \"Build finished\" \"142 tests passed\" --app CI --level success\n"
            + "linpixel notify \"Deploy\" --id deploy --url https://example.com\n"
            + "make && linpixel notify Done || linpixel notify Failed --level error"
    }
    Button {
        text: "Send a test notification"
        icon.name: "notifications"
        onClicked: Notifications.add({ app: "linPixel", title: "Hello from linPixel", body: "This is what a notification looks like.", level: "success", icon: "dialog-ok" })
    }
}
