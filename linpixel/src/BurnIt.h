#pragma once
#include <QObject>
#include <functional>
#include <QProcess>
#include <QTimer>
#include <QVariantList>

// Burn-It (ephemeral sandboxed workspaces) as a single on/off switch in the notch.
// On: `burnit start --here` with the default profile. Off: burn the session, either all at once
// (`burnit stop -y`) or after picking files to keep in burn-it's Airlock (opened in a terminal).
// State is read straight from burn-it's live session files in $XDG_RUNTIME_DIR/burnit/state,
// polled every 2 s (cheap: one small directory), so sessions started from a terminal show up too.
class BurnIt : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool available READ available NOTIFY availableChanged)
    Q_PROPERTY(bool active READ active NOTIFY sessionsChanged)
    Q_PROPERTY(QVariantList sessions READ sessions NOTIFY sessionsChanged)
    Q_PROPERTY(QVariantMap current READ current NOTIFY sessionsChanged)
    Q_PROPERTY(QStringList profiles READ profiles NOTIFY profilesChanged)
    Q_PROPERTY(QString defaultProfile READ defaultProfile NOTIFY profilesChanged)
    Q_PROPERTY(QString busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(QString error READ error NOTIFY errorChanged)

public:
    explicit BurnIt(QObject *parent = nullptr);

    bool available() const { return !m_bin.isEmpty(); }
    bool active() const { return !m_sessions.isEmpty(); }
    QVariantList sessions() const { return m_sessions; }
    QVariantMap current() const { return m_sessions.isEmpty() ? QVariantMap() : m_sessions.first().toMap(); }
    QStringList profiles() const { return m_profiles; }
    QString defaultProfile() const { return m_defaultProfile; }
    QString busy() const { return m_busy; }
    QString error() const { return m_error; }

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void start(const QString &profile = QString());
    Q_INVOKABLE void burn(const QString &id = QString());
    Q_INVOKABLE void keepFiles(const QString &id = QString());
    Q_INVOKABLE void setIdentity(const QString &mode, const QString &id = QString());

signals:
    void availableChanged();
    void sessionsChanged();
    void profilesChanged();
    void busyChanged();
    void errorChanged();
    void started(const QString &id, const QString &profile);
    void burned(const QString &id, const QString &summary);

private:
    void findBinary();
    void readProfiles();
    void scan();
    void updateSizes();
    void run(const QString &busy, const QStringList &args, std::function<void(int, const QString &)> done);
    void setBusy(const QString &b);
    void setError(const QString &e);
    QString idOrCurrent(const QString &id) const;

    QString m_bin;
    QVariantList m_sessions;
    QHash<QString, qint64> m_sizes;
    QStringList m_profiles;
    QString m_defaultProfile;
    QString m_busy;
    QString m_error;
    QString m_snapshot;
    QTimer m_poll;
    QProcess *m_du = nullptr;
    int m_sizeTick = 0;
};
