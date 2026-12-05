#pragma once
#include <QObject>
#include <QThread>
#include <QHash>
#include <QVariantList>
#include <atomic>

// Notification history shown in the notch. Sources:
//  - `linpixel notify ...` from scripts, hooks and CI (JSON over D-Bus);
//  - desktop notifications, in one of two modes:
//    server: linPixel owns org.freedesktop.Notifications (whenever Plasma does not), so
//            actions such as Reply work and nothing else pops up;
//    mirror: Plasma owns it; linPixel reads Notify calls with a read-only monitor and, when
//            "notchOnly" is on, holds a Plasma inhibition so its popups stay hidden (they
//            still go to Plasma's history).
class DesktopNotificationMonitor;
class NotificationServer;

class Notifications : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList items READ items NOTIFY itemsChanged)
    Q_PROPERTY(int unread READ unread NOTIFY itemsChanged)
    Q_PROPERTY(QString mode READ mode NOTIFY modeChanged)          // server | mirror | off
    Q_PROPERTY(bool inhibited READ inhibited NOTIFY inhibitedChanged) // another app asked for quiet (server mode)

public:
    explicit Notifications(QObject *parent = nullptr);
    ~Notifications() override;

    QVariantList items() const { return m_items; }
    int unread() const;

    // JSON payload: {title, body, app, icon, level, id, ttl, actions:[{label,url}]}
    void post(const QString &json);
    Q_INVOKABLE void add(const QVariantMap &n);
    Q_INVOKABLE void dismiss(const QString &id);
    Q_INVOKABLE void markAllRead();
    Q_INVOKABLE void clear();
    Q_INVOKABLE void muteApp(const QString &app);
    Q_INVOKABLE QVariantList search(const QString &query) const;
    Q_INVOKABLE void invoke(const QString &id, const QString &action);

    QString mode() const { return m_mode; }
    bool inhibited() const { return !m_inhibitions.isEmpty(); }

    // Used by NotificationServer.
    uint serverNotify(const QString &app, uint replacesId, const QString &icon, const QString &summary, const QString &body,
                      const QStringList &actions, const QVariantMap &hints, int timeout);
    void serverClose(uint id);
    uint serverInhibit(const QString &who);
    void serverUnInhibit(uint cookie);

signals:
    void itemsChanged();
    void arrived(const QVariantMap &notification);
    void modeChanged();
    void inhibitedChanged();
    // A Plasma on-screen display request (volume, brightness, keyboard layout, ...), to show in the notch.
    void osdRequested(const QString &member, const QVariantList &args);

private slots:
    void onDesktopNotification(const QVariantMap &n);

private:
    void save();
    void load();
    void applyMirrorSetting();
    void updateMode();
    void setPlasmaInhibited(bool on);

    QVariantList m_items;
    NotificationServer *m_server = nullptr;
    QString m_mode = "off";
    uint m_plasmaCookie = 0;
    uint m_nextFdId = 1;
    QHash<uint, QString> m_inhibitions;
    QHash<QString, QString> m_lastIdByApp; // mirror mode: replaces_id targets the app's latest
    uint m_nextCookie = 1;
    DesktopNotificationMonitor *m_monitor = nullptr;
    quint64 m_next = 1;
};

class DesktopNotificationMonitor : public QThread
{
    Q_OBJECT
public:
    using QThread::QThread;
    void stop() { m_stop = true; }

signals:
    void notification(const QVariantMap &n);
    void osd(const QString &member, const QVariantList &args);

protected:
    void run() override;

private:
    std::atomic_bool m_stop{false};
};

class NotificationServer : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.Notifications")
public:
    explicit NotificationServer(Notifications *n) : QObject(n), m_n(n) {}

public slots:
    Q_SCRIPTABLE QStringList GetCapabilities();
    Q_SCRIPTABLE uint Notify(const QString &app_name, uint replaces_id, const QString &app_icon, const QString &summary,
                             const QString &body, const QStringList &actions, const QVariantMap &hints, int expire_timeout);
    Q_SCRIPTABLE void CloseNotification(uint id);
    Q_SCRIPTABLE QString GetServerInformation(QString &vendor, QString &version, QString &spec_version);
    Q_SCRIPTABLE uint Inhibit(const QString &desktop_entry, const QString &reason, const QVariantMap &hints);
    Q_SCRIPTABLE void UnInhibit(uint cookie);

signals:
    Q_SCRIPTABLE void NotificationClosed(uint id, uint reason);
    Q_SCRIPTABLE void ActionInvoked(uint id, const QString &action_key);

private:
    Notifications *m_n;
};
