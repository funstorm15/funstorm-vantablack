#include "SystemControls.h"
#include "Config.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>
#include <QDateTime>
#include <QProcess>
#include <QStandardPaths>

static qint64 nowMs() { return QDateTime::currentMSecsSinceEpoch(); }

// nmcli -t escapes ':' and '\' inside fields with a backslash.
static QStringList splitTerse(const QString &line)
{
    QStringList out;
    QString cur;
    for (int i = 0; i < line.size(); ++i) {
        const QChar c = line[i];
        if (c == '\\' && i + 1 < line.size()) {
            cur += line[++i];
        } else if (c == ':') {
            out << cur;
            cur.clear();
        } else {
            cur += c;
        }
    }
    out << cur;
    return out;
}

static QVariant getProp(const QDBusConnection &bus, const QString &service, const QString &path, const QString &iface, const QString &name)
{
    auto msg = QDBusMessage::createMethodCall(service, path, "org.freedesktop.DBus.Properties", "Get");
    msg << iface << name;
    const QDBusMessage reply = bus.call(msg, QDBus::Block, 1500);
    if (reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty())
        return {};
    return reply.arguments().first().value<QDBusVariant>().variant();
}

SystemControls::SystemControls(QObject *parent)
    : QObject(parent)
{
    m_poll.setInterval(3000);
    connect(&m_poll, &QTimer::timeout, this, &SystemControls::refresh);

    // Event-driven updates when collapsed so the notch status glyphs stay live at 0% idle CPU.
    m_netDebounce.setSingleShot(true);
    m_netDebounce.setInterval(250);
    connect(&m_netDebounce, &QTimer::timeout, this, &SystemControls::refreshNetwork);

    m_btDebounce.setSingleShot(true);
    m_btDebounce.setInterval(250);
    connect(&m_btDebounce, &QTimer::timeout, this, &SystemControls::refreshBluetooth);

    auto sys = QDBusConnection::systemBus();
    sys.connect("org.freedesktop.NetworkManager", "/org/freedesktop/NetworkManager",
                "org.freedesktop.NetworkManager", "StateChanged", this, SLOT(onDbusNetworkEvent()));
    sys.connect("org.freedesktop.NetworkManager", "/org/freedesktop/NetworkManager",
                "org.freedesktop.DBus.Properties", "PropertiesChanged", this, SLOT(onDbusNetworkEvent()));
    sys.connect("org.freedesktop.NetworkManager", QString(),
                "org.freedesktop.NetworkManager.Device.Wireless", "PropertiesChanged", this, SLOT(onDbusNetworkEvent()));
    sys.connect("org.bluez", QString(), "org.freedesktop.DBus.Properties", "PropertiesChanged",
                this, SLOT(onDbusBluetoothEvent()));

    QTimer::singleShot(300, this, &SystemControls::refresh);
}

void SystemControls::onDbusNetworkEvent()
{
    m_netDebounce.start();
}

void SystemControls::onDbusBluetoothEvent()
{
    m_btDebounce.start();
}

SystemControls::~SystemControls()
{
    // Inhibitions are tied to our bus connection and end with the process anyway; be explicit.
    if (m_nightCookie)
        QDBusConnection::sessionBus().call(QDBusMessage::createMethodCall("org.kde.KWin.NightLight", "/org/kde/KWin/NightLight", "org.kde.KWin.NightLight", "uninhibit") << m_nightCookie, QDBus::NoBlock);
}

void SystemControls::setActive(bool a)
{
    if (a == m_active)
        return;
    m_active = a;
    if (a) {
        refresh();
        m_poll.start();
    } else {
        m_poll.stop();
    }
    emit activeChanged();
}

void SystemControls::run(const QString &program, const QStringList &args, std::function<void(const QString &)> done)
{
    if (QStandardPaths::findExecutable(program).isEmpty()) {
        if (done)
            done(QString());
        return;
    }
    auto *p = new QProcess(this);
    p->setProcessChannelMode(QProcess::MergedChannels);
    connect(p, &QProcess::finished, this, [p, done] {
        if (done)
            done(QString::fromUtf8(p->readAll()));
        p->deleteLater();
    });
    QTimer::singleShot(8000, p, [p] { if (p->state() != QProcess::NotRunning) p->kill(); });
    p->start(program, args);
}

void SystemControls::refresh()
{
    refreshNetwork();
    refreshBluetooth();
    refreshBrightness();
    refreshPower();
    restoreNightLight();
    refreshNightLight();
}

// ---------------------------------------------------------------- network (NetworkManager)

void SystemControls::refreshNetwork()
{
    run("nmcli", {"-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device"}, [this](const QString &out) {
        bool wifi = false;
        QString ssid, wired;
        for (const QString &line : out.split('\n', Qt::SkipEmptyParts)) {
            const QStringList f = splitTerse(line);
            if (f.size() < 4)
                continue;
            if (f[1] == "wifi") {
                wifi = true;
                if (f[2] == "connected")
                    ssid = f[3];
            } else if (f[1] == "ethernet" && f[2] == "connected") {
                wired = f[3];
            }
        }
        m_wifiAvailable = wifi;
        m_wifiSsid = ssid;
        m_wired = wired;
        emit networkChanged();
    });
    run("nmcli", {"-t", "radio", "wifi"}, [this](const QString &out) {
        m_wifiEnabled = out.trimmed() == "enabled";
        emit networkChanged();
    });
    run("nmcli", {"-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "device", "wifi", "list", "--rescan", "no"}, [this](const QString &out) {
        QVariantList list;
        QStringList seen;
        int signal = 0;
        for (const QString &line : out.split('\n', Qt::SkipEmptyParts)) {
            const QStringList f = splitTerse(line);
            if (f.size() < 4 || f[1].isEmpty() || seen.contains(f[1]))
                continue;
            seen << f[1];
            const bool inUse = f[0] == "*";
            if (inUse)
                signal = f[2].toInt();
            list << QVariantMap{{"ssid", f[1]}, {"signal", f[2].toInt()}, {"secure", !f[3].isEmpty() && f[3] != "--"}, {"active", inUse}};
            if (list.size() >= 12)
                break;
        }
        m_networks = list;
        m_wifiSignal = signal;
        emit networkChanged();
    });
}

void SystemControls::setWifiEnabled(bool on)
{
    m_wifiEnabled = on;
    emit networkChanged();
    run("nmcli", {"radio", "wifi", on ? "on" : "off"}, [this](const QString &) { QTimer::singleShot(1500, this, &SystemControls::refreshNetwork); });
}

void SystemControls::scanWifi()
{
    m_scanning = true;
    emit networkChanged();
    run("nmcli", {"device", "wifi", "rescan"}, [this](const QString &) {
        QTimer::singleShot(2500, this, [this] {
            m_scanning = false;
            refreshNetwork();
        });
    });
}

// Saved networks connect at once; new secured ones get Plasma's password dialog (its secret agent).
void SystemControls::connectWifi(const QString &ssid)
{
    run("nmcli", {"device", "wifi", "connect", ssid}, [this](const QString &) { refreshNetwork(); });
}

void SystemControls::disconnectWifi()
{
    run("nmcli", {"-t", "-f", "DEVICE,TYPE", "device"}, [this](const QString &out) {
        for (const QString &line : out.split('\n', Qt::SkipEmptyParts)) {
            const QStringList f = splitTerse(line);
            if (f.size() >= 2 && f[1] == "wifi")
                run("nmcli", {"device", "disconnect", f[0]}, [this](const QString &) { refreshNetwork(); });
        }
    });
}

// ---------------------------------------------------------------- bluetooth (BlueZ)

void SystemControls::refreshBluetooth()
{
    run("bluetoothctl", {"show"}, [this](const QString &out) {
        m_btAvailable = out.contains("Controller ");
        m_btPowered = out.contains("Powered: yes");
        if (!m_btAvailable || !m_btPowered)
            m_btConnectedCount = 0;
        emit bluetoothChanged();
        if (!m_btAvailable)
            return;
        run("bluetoothctl", {"devices", "Paired"}, [this](const QString &paired) {
            run("bluetoothctl", {"devices", "Connected"}, [this, paired](const QString &connected) {
                QVariantList list;
                int connectedCount = 0;
                for (const QString &line : paired.split('\n', Qt::SkipEmptyParts)) {
                    if (!line.startsWith("Device "))
                        continue;
                    const QString mac = line.section(' ', 1, 1), name = line.section(' ', 2);
                    const bool isConn = connected.contains(mac);
                    if (isConn)
                        ++connectedCount;
                    list << QVariantMap{{"mac", mac}, {"name", name}, {"connected", isConn}};
                }
                std::stable_sort(list.begin(), list.end(), [](const QVariant &a, const QVariant &b) {
                    return a.toMap().value("connected").toBool() > b.toMap().value("connected").toBool();
                });
                m_btConnectedCount = connectedCount;
                m_btDevices = list;
                emit bluetoothChanged();
            });
        });
    });
}

void SystemControls::setBtPowered(bool on)
{
    m_btPowered = on;
    emit bluetoothChanged();
    run("bluetoothctl", {"power", on ? "on" : "off"}, [this](const QString &) { refreshBluetooth(); });
}

void SystemControls::toggleBtDevice(const QString &mac, bool connected)
{
    run("bluetoothctl", {connected ? "disconnect" : "connect", mac}, [this](const QString &) { refreshBluetooth(); });
}

// ---------------------------------------------------------------- brightness (Plasma)

void SystemControls::refreshBrightness()
{
    if (nowMs() - m_lastBrightnessSet < 1500)
        return; // don't fight the slider
    auto bus = QDBusConnection::sessionBus();
    if (m_display.isEmpty()) {
        const QStringList names = getProp(bus, "org.kde.ScreenBrightness", "/org/kde/ScreenBrightness", "org.kde.ScreenBrightness", "DisplaysDBusNames").toStringList();
        m_display = names.value(0);
    }
    if (m_display.isEmpty())
        return;
    const QString path = "/org/kde/ScreenBrightness/" + m_display;
    m_maxBrightness = getProp(bus, "org.kde.ScreenBrightness", path, "org.kde.ScreenBrightness.Display", "MaxBrightness").toInt();
    m_rawBrightness = getProp(bus, "org.kde.ScreenBrightness", path, "org.kde.ScreenBrightness.Display", "Brightness").toInt();
    emit brightnessChanged();
}

int SystemControls::brightness() const
{
    return m_maxBrightness > 0 ? qRound(100.0 * m_rawBrightness / m_maxBrightness) : 0;
}

void SystemControls::setBrightness(int percent)
{
    if (m_display.isEmpty())
        refreshBrightness();
    if (m_display.isEmpty() || m_maxBrightness <= 0)
        return;
    m_lastBrightnessSet = nowMs();
    m_rawBrightness = qBound(1, qRound(percent / 100.0 * m_maxBrightness), m_maxBrightness);
    auto msg = QDBusMessage::createMethodCall("org.kde.ScreenBrightness", "/org/kde/ScreenBrightness/" + m_display,
                                              "org.kde.ScreenBrightness.Display", "SetBrightness");
    msg << m_rawBrightness << uint(0);
    QDBusConnection::sessionBus().asyncCall(msg);
    emit brightnessChanged();
}

// ---------------------------------------------------------------- power (power-profiles-daemon, UPower)

void SystemControls::refreshPower()
{
    auto sys = QDBusConnection::systemBus();
    m_profile = getProp(sys, "net.hadess.PowerProfiles", "/net/hadess/PowerProfiles", "net.hadess.PowerProfiles", "ActiveProfile").toString();
    if (m_profiles.isEmpty() && !m_profile.isEmpty()) {
        const QVariant v = getProp(sys, "net.hadess.PowerProfiles", "/net/hadess/PowerProfiles", "net.hadess.PowerProfiles", "Profiles");
        const QDBusArgument arg = v.value<QDBusArgument>();
        QList<QVariantMap> profiles;
        if (arg.currentType() == QDBusArgument::ArrayType)
            arg >> profiles;
        for (const QVariantMap &p : profiles)
            m_profiles << p.value("Profile").toString();
        if (m_profiles.isEmpty())
            m_profiles = {"power-saver", "balanced", "performance"};
    }
    const QString dev = "/org/freedesktop/UPower/devices/DisplayDevice";
    const qint64 empty = getProp(sys, "org.freedesktop.UPower", dev, "org.freedesktop.UPower.Device", "TimeToEmpty").toLongLong();
    const qint64 full = getProp(sys, "org.freedesktop.UPower", dev, "org.freedesktop.UPower.Device", "TimeToFull").toLongLong();
    auto fmt = [](qint64 s) { return s >= 3600 ? QString("%1h %2m").arg(s / 3600).arg((s % 3600) / 60) : QString("%1m").arg(s / 60); };
    m_batteryTime = empty > 0 ? fmt(empty) + " left" : full > 0 ? fmt(full) + " to full" : QString();
    emit powerChanged();
}

void SystemControls::setPowerProfile(const QString &profile)
{
    m_profile = profile;
    emit powerChanged();
    auto msg = QDBusMessage::createMethodCall("net.hadess.PowerProfiles", "/net/hadess/PowerProfiles", "org.freedesktop.DBus.Properties", "Set");
    msg << QStringLiteral("net.hadess.PowerProfiles") << QStringLiteral("ActiveProfile") << QVariant::fromValue(QDBusVariant(profile));
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(msg), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        refreshPower();
    });
}

// ---------------------------------------------------------------- night light (KWin)

void SystemControls::refreshNightLight()
{
    auto bus = QDBusConnection::sessionBus();
    const QString s = "org.kde.KWin.NightLight", p = "/org/kde/KWin/NightLight";
    m_nightAvailable = getProp(bus, s, p, s, "available").toBool();
    const bool enabled = getProp(bus, s, p, s, "enabled").toBool();
    const bool inhibited = getProp(bus, s, p, s, "inhibited").toBool();
    m_nightRunning = m_nightAvailable && enabled && !inhibited;
    emit nightLightChanged();
}

void SystemControls::toggleNightLight()
{
    auto bus = QDBusConnection::sessionBus();
    const QString s = "org.kde.KWin.NightLight", p = "/org/kde/KWin/NightLight";
    if (!getProp(bus, s, p, s, "enabled").toBool()) {
        openSettings("kcm_nightlight"); // not set up yet
        return;
    }
    if (m_nightCookie) {
        bus.call(QDBusMessage::createMethodCall(s, p, s, "uninhibit") << m_nightCookie, QDBus::Block, 1500);
        m_nightCookie = 0;
    } else {
        const QDBusMessage r = bus.call(QDBusMessage::createMethodCall(s, p, s, "inhibit"), QDBus::Block, 1500);
        if (!r.arguments().isEmpty())
            m_nightCookie = r.arguments().first().toUInt();
    }
    // KWin's inhibition ends with this process, so remember the choice and apply it again on
    // the next start (otherwise every restart or re-login would turn night light back on).
    if (auto *cfg = Config::instance())
        cfg->set(QStringLiteral("nightLightOff"), m_nightCookie != 0);
    QTimer::singleShot(200, this, &SystemControls::refreshNightLight);
}

void SystemControls::restoreNightLight()
{
    auto *cfg = Config::instance();
    if (!cfg || !cfg->get(QStringLiteral("nightLightOff"), false).toBool() || m_nightCookie)
        return;
    auto bus = QDBusConnection::sessionBus();
    const QString s = "org.kde.KWin.NightLight", p = "/org/kde/KWin/NightLight";
    if (!getProp(bus, s, p, s, "enabled").toBool())
        return;
    const QDBusMessage r = bus.call(QDBusMessage::createMethodCall(s, p, s, "inhibit"), QDBus::Block, 1500);
    if (!r.arguments().isEmpty())
        m_nightCookie = r.arguments().first().toUInt();
    QTimer::singleShot(200, this, &SystemControls::refreshNightLight);
}

// ---------------------------------------------------------------- do not disturb, keep awake

void SystemControls::setDoNotDisturb(bool on)
{
    auto bus = QDBusConnection::sessionBus();
    const QString s = "org.freedesktop.Notifications", p = "/org/freedesktop/Notifications";
    if (on && !m_dndCookie) {
        auto msg = QDBusMessage::createMethodCall(s, p, s, "Inhibit");
        msg << QStringLiteral("linpixel") << QStringLiteral("Do not disturb") << QVariantMap();
        const QDBusMessage r = bus.call(msg, QDBus::Block, 1500);
        if (!r.arguments().isEmpty())
            m_dndCookie = r.arguments().first().toUInt();
    } else if (!on && m_dndCookie) {
        bus.call(QDBusMessage::createMethodCall(s, p, s, "UnInhibit") << m_dndCookie, QDBus::Block, 1500);
        m_dndCookie = 0;
    }
    emit dndChanged();
}

void SystemControls::setKeepAwake(bool on)
{
    auto bus = QDBusConnection::sessionBus();
    const QString s = "org.freedesktop.ScreenSaver", p = "/ScreenSaver";
    if (on && !m_awakeCookie) {
        auto msg = QDBusMessage::createMethodCall(s, p, s, "Inhibit");
        msg << QStringLiteral("linPixel") << QStringLiteral("Keep awake is on");
        const QDBusMessage r = bus.call(msg, QDBus::Block, 1500);
        if (!r.arguments().isEmpty())
            m_awakeCookie = r.arguments().first().toUInt();
    } else if (!on && m_awakeCookie) {
        bus.call(QDBusMessage::createMethodCall(s, p, s, "UnInhibit") << m_awakeCookie, QDBus::Block, 1500);
        m_awakeCookie = 0;
    }
    emit keepAwakeChanged();
}

// ---------------------------------------------------------------- session

void SystemControls::sessionAction(const QString &action)
{
    if (action == "lock") {
        QProcess::startDetached("loginctl", {"lock-session"});
    } else if (action == "sleep") {
        QProcess::startDetached("systemctl", {"suspend"});
    } else {
        // Plasma's own confirmation dialogs (with the countdown) for anything that ends the session.
        const QString method = action == "logout" ? "promptLogout" : action == "restart" ? "promptReboot" : "promptShutDown";
        QDBusConnection::sessionBus().asyncCall(QDBusMessage::createMethodCall("org.kde.LogoutPrompt", "/LogoutPrompt", "org.kde.LogoutPrompt", method));
    }
}

void SystemControls::openSettings(const QString &module)
{
    QProcess::startDetached("systemsettings", {module});
}
