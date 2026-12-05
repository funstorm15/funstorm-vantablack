#pragma once
#include <QHash>
#include <QObject>
#include <QTimer>
#include <QVariantList>

class QNetworkAccessManager;

// Claude Code sessions, live from its hooks (`linpixel agent` reads the hook event on stdin
// and forwards it over D-Bus), plus the account's usage limits (5-hour / weekly windows).
class Agents : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList sessions READ sessions NOTIFY sessionsChanged)
    Q_PROPERTY(int working READ working NOTIFY sessionsChanged)
    Q_PROPERTY(int waiting READ waiting NOTIFY sessionsChanged)
    Q_PROPERTY(bool hooksInstalled READ hooksInstalled NOTIFY hooksChanged)
    Q_PROPERTY(bool claudeInstalled READ claudeInstalled CONSTANT)
    Q_PROPERTY(QVariantList usage READ usage NOTIFY usageChanged)
    Q_PROPERTY(QString usagePlan READ usagePlan NOTIFY usageChanged)
    Q_PROPERTY(QString usageState READ usageState NOTIFY usageChanged)
    Q_PROPERTY(QString usageMessage READ usageMessage NOTIFY usageChanged)
    Q_PROPERTY(qint64 usageCheckedAt READ usageCheckedAt NOTIFY usageChanged)

public:
    explicit Agents(QObject *parent = nullptr);

    void ingest(const QString &json);
    QVariantList sessions() const;
    int working() const;
    int waiting() const;
    bool hooksInstalled() const { return m_hooksInstalled; }
    bool claudeInstalled() const;
    QVariantList usage() const { return m_usage; }
    QString usagePlan() const { return m_plan; }
    QString usageState() const { return m_usageState; }
    QString usageMessage() const { return m_usageMessage; }
    qint64 usageCheckedAt() const { return m_usageCheckedAt; }

    Q_INVOKABLE void focus(const QString &session);
    Q_INVOKABLE void forget(const QString &session);
    Q_INVOKABLE void clearDone();
    Q_INVOKABLE bool installHooks(const QString &executable);
    Q_INVOKABLE bool removeHooks();
    Q_INVOKABLE void refreshUsage(bool force = true);

    // Used by the CLI side (`linpixel agent`): turns a hook event into the line we send.
    static QString hookLine(const QByteArray &stdinJson);

signals:
    void sessionsChanged();
    void hooksChanged();
    void usageChanged();
    void attention(const QString &title, const QString &kind, const QString &message);
    void focusRequested(const QVariantList &pids);

private:
    struct Session {
        QString id, cwd, title, status = "idle", message, tool;
        qint64 started = 0, updated = 0, statusSince = 0;
        int pid = 0;
        QVariantList pids;
    };
    void checkAlive();
    void checkHooks();
    QString settingsPath() const;

    QHash<QString, Session> m_sessions;
    QTimer m_alive, m_usageTimer;
    bool m_hooksInstalled = false;
    QNetworkAccessManager *m_net;
    QVariantList m_usage;
    QString m_plan, m_usageState = "idle", m_usageMessage;
    qint64 m_usageCheckedAt = 0;
};
