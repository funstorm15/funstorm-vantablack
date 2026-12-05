#include "Notifications.h"
#include "Config.h"

#include <QCryptographicHash>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusServiceWatcher>
#include <QDateTime>
#include <QDir>
#include <QImage>
#include <QTimer>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSaveFile>
#include <QCoreApplication>
#include <QUrl>
#include <dbus/dbus.h>

static const int kMaxHistory = 150;
static const QString kNotifyService = QStringLiteral("org.freedesktop.Notifications");
static const QString kNotifyPath = QStringLiteral("/org/freedesktop/Notifications");

Notifications::Notifications(QObject *parent)
    : QObject(parent)
{
    load();
    // Offer to be the notification server: we get the name whenever Plasma does not hold it
    // (Notifications turned off in the system tray, or plasmashell not running).
    m_server = new NotificationServer(this);
    auto bus = QDBusConnection::sessionBus();
    bus.registerObject(kNotifyPath, m_server, QDBusConnection::ExportScriptableSlots | QDBusConnection::ExportScriptableSignals);
    connect(bus.interface(), &QDBusConnectionInterface::serviceRegistered, this, [this](const QString &name) {
        if (name == kNotifyService)
            updateMode();
    });
    auto *watcher = new QDBusServiceWatcher(kNotifyService, bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watcher, &QDBusServiceWatcher::serviceOwnerChanged, this, [this] { QTimer::singleShot(0, this, &Notifications::updateMode); });
    bus.interface()->registerService(kNotifyService, QDBusConnectionInterface::QueueService, QDBusConnectionInterface::DontAllowReplacement);
    updateMode();
    connect(Config::instance(), &Config::settingChanged, this, [this](const QString &k) {
        if (k == "mirrorDesktopNotifications" || k == "notchOnly")
            updateMode();
    });
}

void Notifications::updateMode()
{
    auto bus = QDBusConnection::sessionBus();
    const bool server = bus.interface()->serviceOwner(kNotifyService).value() == bus.baseService();
    const QString mode = server ? "server" : Config::instance()->value("mirrorDesktopNotifications").toBool() ? "mirror" : "off";
    if (server)
        m_plasmaCookie = 0; // an inhibition held on the old owner died with it
    applyMirrorSetting();
    setPlasmaInhibited(mode == "mirror" && Config::instance()->value("notchOnly").toBool());
    if (mode != m_mode) {
        m_mode = mode;
        emit modeChanged();
    }
}

// Ask Plasma to keep its popups hidden while the notch shows notifications (like Do not disturb,
// but scoped to linPixel's lifetime: the inhibition ends when linPixel quits or crashes).
void Notifications::setPlasmaInhibited(bool on)
{
    auto bus = QDBusConnection::sessionBus();
    if (on && !m_plasmaCookie) {
        auto msg = QDBusMessage::createMethodCall(kNotifyService, kNotifyPath, kNotifyService, "Inhibit");
        msg << QStringLiteral("linpixel") << QStringLiteral("Notifications are shown in linPixel") << QVariantMap();
        const QDBusMessage r = bus.call(msg, QDBus::Block, 2000);
        if (r.type() == QDBusMessage::ReplyMessage && !r.arguments().isEmpty())
            m_plasmaCookie = r.arguments().first().toUInt();
    } else if (!on && m_plasmaCookie) {
        bus.call(QDBusMessage::createMethodCall(kNotifyService, kNotifyPath, kNotifyService, "UnInhibit") << m_plasmaCookie, QDBus::NoBlock);
        m_plasmaCookie = 0;
    }
}

Notifications::~Notifications()
{
    setPlasmaInhibited(false);
    if (m_monitor) {
        m_monitor->stop();
        m_monitor->wait(1500);
    }
    save();
}

void Notifications::applyMirrorSetting()
{
    auto bus = QDBusConnection::sessionBus();
    const bool server = bus.interface()->serviceOwner(kNotifyService).value() == bus.baseService();
    Q_UNUSED(server)
    const bool on = true; // OSD capture always; Notify handling is filtered by mode
    if (on && !m_monitor) {
        m_monitor = new DesktopNotificationMonitor(this);
        connect(m_monitor, &DesktopNotificationMonitor::notification, this, &Notifications::onDesktopNotification, Qt::QueuedConnection);
        connect(m_monitor, &DesktopNotificationMonitor::osd, this, &Notifications::osdRequested, Qt::QueuedConnection);
        m_monitor->start();
    } else if (!on && m_monitor) {
        m_monitor->stop();
        m_monitor->wait(1500);
        delete m_monitor;
        m_monitor = nullptr;
    }
}

int Notifications::unread() const
{
    int n = 0;
    for (const QVariant &v : m_items)
        if (!v.toMap().value("read").toBool())
            ++n;
    return n;
}

void Notifications::post(const QString &json)
{
    const QJsonObject o = QJsonDocument::fromJson(json.toUtf8()).object();
    if (o.value("op").toString() == "dismiss") {
        dismiss(o.value("id").toString());
        return;
    }
    QVariantMap n = o.toVariantMap();
    if (n.value("title").toString().isEmpty())
        return;
    n["source"] = "cli";
    add(n);
}

static QString plainText(QString s)
{
    s.remove(QRegularExpression("<[^>]*>"));
    s.replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", "\"").replace("&apos;", "'").replace("&#39;", "'").replace("&nbsp;", " ").replace("&amp;", "&");
    return s.trimmed();
}

void Notifications::onDesktopNotification(const QVariantMap &d)
{
    if (m_mode != "mirror")
        return; // server mode receives Notify directly; "off" shows none
    const QString app = d.value("app").toString(), title = d.value("title").toString();
    const QString body = plainText(d.value("body").toString());
    if (title.isEmpty() && body.isEmpty())
        return;
    // Skip what Plasma itself echoes for media and volume: the notch shows those already.
    if (app == "Plasma Workspace" && title.isEmpty())
        return;
    // Icon preference: the notification's own image, then its icon, then the app's desktop entry.
    QString icon = d.value("image").toString();
    if (icon.isEmpty())
        icon = d.value("icon").toString();
    if (icon.startsWith("file://"))
        icon = QUrl(icon).toLocalFile();
    if (icon.isEmpty())
        icon = d.value("desktopEntry").toString();
    QVariantMap n{{"app", app}, {"icon", icon}, {"title", title.isEmpty() ? app : plainText(title)},
                  {"body", body.left(400)}, {"source", "desktop"},
                  {"level", d.value("urgency").toInt() >= 2 ? "warning" : "info"}};
    // We never see Plasma's ids, so a replacement targets this app's latest notification.
    if (d.value("replaces").toUInt() != 0 && m_lastIdByApp.contains(app))
        n["id"] = m_lastIdByApp.value(app);
    add(n);
    if (!m_items.isEmpty())
        m_lastIdByApp.insert(app, m_items.first().toMap().value("id").toString());
}

void Notifications::add(const QVariantMap &in)
{
    QVariantMap n = in;
    const QString app = n.value("app").toString();
    if (Config::instance()->value("mutedApps").toStringList().contains(app, Qt::CaseInsensitive))
        return;
    n["title"] = n.value("title").toString().left(120);
    n["body"] = n.value("body").toString().left(400);
    if (n.value("level").toString().isEmpty())
        n["level"] = "info";
    n["time"] = QDateTime::currentMSecsSinceEpoch();
    n["read"] = false;
    QString id = n.value("id").toString();
    if (id.isEmpty())
        id = "n" + QString::number(QDateTime::currentMSecsSinceEpoch()) + "-" + QString::number(m_next++);
    n["id"] = id;
    // Same id replaces (progress updates).
    for (int i = 0; i < m_items.size(); ++i)
        if (m_items[i].toMap().value("id").toString() == id) {
            m_items.removeAt(i);
            break;
        }
    m_items.prepend(n);
    while (m_items.size() > kMaxHistory)
        m_items.removeLast();
    emit itemsChanged();
    emit arrived(n);
    save();
}

void Notifications::dismiss(const QString &id)
{
    for (int i = 0; i < m_items.size(); ++i)
        if (m_items[i].toMap().value("id").toString() == id) {
            if (const uint fd = m_items[i].toMap().value("fdId").toUInt())
                emit m_server->NotificationClosed(fd, 2);
            m_items.removeAt(i);
            emit itemsChanged();
            save();
            return;
        }
}

void Notifications::markAllRead()
{
    bool any = false;
    for (QVariant &v : m_items) {
        QVariantMap m = v.toMap();
        if (!m.value("read").toBool()) {
            m["read"] = true;
            v = m;
            any = true;
        }
    }
    if (any) {
        emit itemsChanged();
        save();
    }
}

void Notifications::clear()
{
    m_items.clear();
    emit itemsChanged();
    save();
}

void Notifications::muteApp(const QString &app)
{
    QStringList muted = Config::instance()->value("mutedApps").toStringList();
    if (!muted.contains(app)) {
        muted << app;
        Config::instance()->set("mutedApps", muted);
    }
}

QVariantList Notifications::search(const QString &q) const
{
    QVariantList out;
    for (const QVariant &v : m_items) {
        const QVariantMap m = v.toMap();
        if (m.value("title").toString().contains(q, Qt::CaseInsensitive) || m.value("body").toString().contains(q, Qt::CaseInsensitive)
            || m.value("app").toString().contains(q, Qt::CaseInsensitive))
            out << m;
    }
    return out;
}

void Notifications::save()
{
    QSaveFile f(Config::dataDir() + "/notifications.json");
    if (f.open(QIODevice::WriteOnly)) {
        f.write(QJsonDocument(QJsonArray::fromVariantList(m_items)).toJson(QJsonDocument::Compact));
        f.commit();
    }
}

void Notifications::load()
{
    QFile f(Config::dataDir() + "/notifications.json");
    if (f.open(QIODevice::ReadOnly))
        m_items = QJsonDocument::fromJson(f.readAll()).array().toVariantList();
    // Drop anything older than a week.
    const qint64 cutoff = QDateTime::currentMSecsSinceEpoch() - 7LL * 24 * 3600 * 1000;
    for (int i = m_items.size() - 1; i >= 0; --i)
        if (m_items[i].toMap().value("time").toLongLong() < cutoff)
            m_items.removeAt(i);
}

// ---------------------------------------------------------------- desktop monitor

static QString iterString(DBusMessageIter *it)
{
    if (dbus_message_iter_get_arg_type(it) != DBUS_TYPE_STRING)
        return {};
    const char *s = nullptr;
    dbus_message_iter_get_basic(it, &s);
    return QString::fromUtf8(s);
}

// Pulls what we use from the a{sv} hints: desktop-entry, image-path, urgency and image-data.
static void readHints(DBusMessageIter *hints, QVariantMap &out)
{
    if (dbus_message_iter_get_arg_type(hints) != DBUS_TYPE_ARRAY)
        return;
    DBusMessageIter arr;
    dbus_message_iter_recurse(hints, &arr);
    while (dbus_message_iter_get_arg_type(&arr) == DBUS_TYPE_DICT_ENTRY) {
        DBusMessageIter entry, var;
        dbus_message_iter_recurse(&arr, &entry);
        const QString key = iterString(&entry);
        dbus_message_iter_next(&entry);
        if (dbus_message_iter_get_arg_type(&entry) == DBUS_TYPE_VARIANT) {
            dbus_message_iter_recurse(&entry, &var);
            const int type = dbus_message_iter_get_arg_type(&var);
            if (key == "desktop-entry" && type == DBUS_TYPE_STRING) {
                out["desktopEntry"] = iterString(&var);
            } else if ((key == "image-path" || key == "image_path") && type == DBUS_TYPE_STRING) {
                if (!out.contains("image"))
                    out["image"] = iterString(&var);
            } else if (key == "urgency" && type == DBUS_TYPE_BYTE) {
                unsigned char u = 0;
                dbus_message_iter_get_basic(&var, &u);
                out["urgency"] = int(u);
            } else if ((key == "image-data" || key == "image_data" || key == "icon_data") && type == DBUS_TYPE_STRUCT) {
                DBusMessageIter st;
                dbus_message_iter_recurse(&var, &st);
                dbus_int32_t v[3] = {0, 0, 0}, bps = 0, ch = 0;
                dbus_bool_t alpha = false;
                for (int i = 0; i < 3; ++i) { dbus_message_iter_get_basic(&st, &v[i]); dbus_message_iter_next(&st); }
                dbus_message_iter_get_basic(&st, &alpha); dbus_message_iter_next(&st);
                dbus_message_iter_get_basic(&st, &bps); dbus_message_iter_next(&st);
                dbus_message_iter_get_basic(&st, &ch); dbus_message_iter_next(&st);
                if (dbus_message_iter_get_arg_type(&st) == DBUS_TYPE_ARRAY && bps == 8 && v[0] > 0 && v[1] > 0) {
                    DBusMessageIter bytes;
                    dbus_message_iter_recurse(&st, &bytes);
                    const unsigned char *data = nullptr;
                    int len = 0;
                    dbus_message_iter_get_fixed_array(&bytes, &data, &len);
                    if (data && len >= v[2] * v[1]) {
                        const QImage img(data, v[0], v[1], v[2], alpha ? QImage::Format_RGBA8888 : QImage::Format_RGB888);
                        const QByteArray raw(reinterpret_cast<const char *>(data), len);
                        const QString dir = Config::cacheDir() + "/notify";
                        QDir().mkpath(dir);
                        const QString file = dir + "/" + QCryptographicHash::hash(raw, QCryptographicHash::Md5).toHex() + ".png";
                        if (QFile::exists(file) || img.scaled(96, 96, Qt::KeepAspectRatio, Qt::SmoothTransformation).save(file, "PNG"))
                            out["image"] = file;
                    }
                }
            }
        }
        dbus_message_iter_next(&arr);
    }
}

void DesktopNotificationMonitor::run()
{
    DBusError err;
    dbus_error_init(&err);
    DBusConnection *conn = dbus_bus_get_private(DBUS_BUS_SESSION, &err);
    if (!conn) {
        dbus_error_free(&err);
        return;
    }
    dbus_connection_set_exit_on_disconnect(conn, false);

    DBusMessage *msg = dbus_message_new_method_call("org.freedesktop.DBus", "/org/freedesktop/DBus",
                                                    "org.freedesktop.DBus.Monitoring", "BecomeMonitor");
    const char *rules[] = {"type='method_call',interface='org.freedesktop.Notifications',member='Notify'",
                           "type='method_call',interface='org.kde.osdService'"};
    DBusMessageIter it, arr;
    dbus_message_iter_init_append(msg, &it);
    dbus_message_iter_open_container(&it, DBUS_TYPE_ARRAY, "s", &arr);
    for (const char *rule : rules)
        dbus_message_iter_append_basic(&arr, DBUS_TYPE_STRING, &rule);
    dbus_message_iter_close_container(&it, &arr);
    dbus_uint32_t flags = 0;
    dbus_message_iter_append_basic(&it, DBUS_TYPE_UINT32, &flags);
    DBusMessage *reply = dbus_connection_send_with_reply_and_block(conn, msg, 3000, &err);
    dbus_message_unref(msg);
    if (!reply) {
        dbus_error_free(&err);
        dbus_connection_close(conn);
        dbus_connection_unref(conn);
        return;
    }
    dbus_message_unref(reply);

    while (!m_stop && dbus_connection_read_write(conn, 400)) {
        while (DBusMessage *m = dbus_connection_pop_message(conn)) {
            if (dbus_message_get_type(m) == DBUS_MESSAGE_TYPE_METHOD_CALL && dbus_message_has_interface(m, "org.kde.osdService")) {
                QVariantList args;
                DBusMessageIter a;
                if (dbus_message_iter_init(m, &a)) {
                    do {
                        const int t = dbus_message_iter_get_arg_type(&a);
                        if (t == DBUS_TYPE_INT32) { dbus_int32_t v; dbus_message_iter_get_basic(&a, &v); args << int(v); }
                        else if (t == DBUS_TYPE_UINT32) { dbus_uint32_t v; dbus_message_iter_get_basic(&a, &v); args << uint(v); }
                        else if (t == DBUS_TYPE_BOOLEAN) { dbus_bool_t v; dbus_message_iter_get_basic(&a, &v); args << bool(v); }
                        else if (t == DBUS_TYPE_STRING) args << iterString(&a);
                    } while (dbus_message_iter_next(&a));
                }
                emit osd(QString::fromLatin1(dbus_message_get_member(m)), args);
            } else if (dbus_message_get_type(m) == DBUS_MESSAGE_TYPE_METHOD_CALL && dbus_message_has_member(m, "Notify")) {
                DBusMessageIter a;
                if (dbus_message_iter_init(m, &a)) {
                    QVariantMap n;
                    n["app"] = iterString(&a);
                    dbus_message_iter_next(&a);
                    dbus_uint32_t replaces = 0;
                    if (dbus_message_iter_get_arg_type(&a) == DBUS_TYPE_UINT32)
                        dbus_message_iter_get_basic(&a, &replaces);
                    n["replaces"] = uint(replaces);
                    dbus_message_iter_next(&a);
                    n["icon"] = iterString(&a);
                    dbus_message_iter_next(&a);
                    n["title"] = iterString(&a);
                    dbus_message_iter_next(&a);
                    n["body"] = iterString(&a);
                    dbus_message_iter_next(&a); // actions
                    dbus_message_iter_next(&a); // hints
                    readHints(&a, n);
                    emit notification(n);
                }
            }
            dbus_message_unref(m);
        }
    }
    dbus_connection_close(conn);
    dbus_connection_unref(conn);
}

// ---------------------------------------------------------------- server mode

void Notifications::invoke(const QString &id, const QString &action)
{
    for (int i = 0; i < m_items.size(); ++i) {
        const QVariantMap m = m_items[i].toMap();
        if (m.value("id").toString() != id)
            continue;
        const uint fd = m.value("fdId").toUInt();
        if (fd && m_mode == "server") {
            emit m_server->ActionInvoked(fd, action);
            if (!m.value("resident").toBool()) {
                emit m_server->NotificationClosed(fd, 2);
                QVariantMap read = m;
                read["read"] = true;
                read["actions"] = QVariantList();
                read.remove("defaultAction");
                m_items[i] = read;
                emit itemsChanged();
            }
        }
        return;
    }
}

static QString saveImageData(const QVariant &v)
{
    if (!v.canConvert<QDBusArgument>())
        return {};
    const QDBusArgument arg = v.value<QDBusArgument>();
    int w = 0, h = 0, stride = 0, bps = 0, channels = 0;
    bool alpha = false;
    QByteArray data;
    arg.beginStructure();
    arg >> w >> h >> stride >> alpha >> bps >> channels >> data;
    arg.endStructure();
    if (w <= 0 || h <= 0 || bps != 8 || data.size() < stride * h)
        return {};
    QImage img(reinterpret_cast<const uchar *>(data.constData()), w, h, stride, alpha ? QImage::Format_RGBA8888 : QImage::Format_RGB888);
    const QString dir = Config::cacheDir() + "/notify";
    QDir().mkpath(dir);
    const QString file = dir + "/" + QCryptographicHash::hash(data, QCryptographicHash::Md5).toHex() + ".png";
    if (!QFile::exists(file))
        img.scaled(96, 96, Qt::KeepAspectRatio, Qt::SmoothTransformation).save(file, "PNG");
    return file;
}

uint Notifications::serverNotify(const QString &app, uint replacesId, const QString &icon, const QString &summary, const QString &body,
                                 const QStringList &actions, const QVariantMap &hints, int timeout)
{
    const uint fd = replacesId ? replacesId : m_nextFdId++;
    QString image = saveImageData(hints.value("image-data", hints.value("image_data", hints.value("icon_data"))));
    if (image.isEmpty())
        image = hints.value("image-path", hints.value("image_path")).toString();
    if (image.startsWith("file://"))
        image = QUrl(image).toLocalFile();
    QString iconName = image.isEmpty() ? icon : image;
    if (iconName.startsWith("file://"))
        iconName = QUrl(iconName).toLocalFile();
    if (iconName.isEmpty())
        iconName = hints.value("desktop-entry").toString();

    QVariantList acts;
    QString defaultAction;
    for (int i = 0; i + 1 < actions.size(); i += 2) {
        if (actions[i] == "default")
            defaultAction = actions[i];
        else if (!actions[i + 1].isEmpty())
            acts << QVariantMap{{"id", actions[i]}, {"label", actions[i + 1]}};
    }
    QString cleanBody = body;
    cleanBody.remove(QRegularExpression("<[^>]*>"));
    cleanBody.replace("&amp;", "&").replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", "\"").replace("&apos;", "'");
    const int urgency = hints.value("urgency").toInt();

    QVariantMap n{{"id", "fd" + QString::number(fd)}, {"fdId", fd}, {"app", app}, {"icon", iconName},
                  {"title", summary.isEmpty() ? app : summary}, {"body", cleanBody}, {"source", "desktop"},
                  {"level", urgency >= 2 ? "warning" : "info"}, {"actions", acts}, {"resident", hints.value("resident").toBool()}};
    if (!defaultAction.isEmpty())
        n["defaultAction"] = defaultAction;
    if (timeout > 0)
        n["ttl"] = std::clamp(timeout / 1000, 2, 15);
    add(n);
    return fd;
}

void Notifications::serverClose(uint id)
{
    for (int i = 0; i < m_items.size(); ++i)
        if (m_items[i].toMap().value("fdId").toUInt() == id) {
            m_items.removeAt(i);
            emit itemsChanged();
            emit m_server->NotificationClosed(id, 3);
            return;
        }
}

uint Notifications::serverInhibit(const QString &who)
{
    const uint cookie = m_nextCookie++;
    m_inhibitions.insert(cookie, who);
    emit inhibitedChanged();
    return cookie;
}

void Notifications::serverUnInhibit(uint cookie)
{
    if (m_inhibitions.remove(cookie))
        emit inhibitedChanged();
}

QStringList NotificationServer::GetCapabilities()
{
    return {"body", "actions", "icon-static", "persistence", "inhibitions"};
}

uint NotificationServer::Notify(const QString &app_name, uint replaces_id, const QString &app_icon, const QString &summary,
                                const QString &body, const QStringList &actions, const QVariantMap &hints, int expire_timeout)
{
    return m_n->serverNotify(app_name, replaces_id, app_icon, summary, body, actions, hints, expire_timeout);
}

void NotificationServer::CloseNotification(uint id) { m_n->serverClose(id); }

QString NotificationServer::GetServerInformation(QString &vendor, QString &version, QString &spec_version)
{
    vendor = "linPixel";
    version = QCoreApplication::applicationVersion();
    spec_version = "1.2";
    return "linPixel";
}

uint NotificationServer::Inhibit(const QString &desktop_entry, const QString &reason, const QVariantMap &)
{
    return m_n->serverInhibit(desktop_entry + ": " + reason);
}

void NotificationServer::UnInhibit(uint cookie) { m_n->serverUnInhibit(cookie); }
