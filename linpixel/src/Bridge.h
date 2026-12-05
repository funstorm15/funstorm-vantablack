#pragma once
#include <QObject>

class Shell;
class Notifications;
class Agents;

// The D-Bus entry point (io.linpixel.app /Bridge). The `linpixel` CLI verbs and the
// KWin watcher script talk to the running instance through it.
class Bridge : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "io.linpixel.Bridge")

public:
    Bridge(Shell *shell, Notifications *notifications, Agents *agents, QObject *parent = nullptr)
        : QObject(parent), m_shell(shell), m_notifications(notifications), m_agents(agents) {}

public slots:
    Q_SCRIPTABLE void Toggle(const QString &tab);
    Q_SCRIPTABLE void OpenSettings();
    Q_SCRIPTABLE void ToggleLauncher();
    Q_SCRIPTABLE void Notify(const QString &json);
    Q_SCRIPTABLE void AgentEvent(const QString &json);
    Q_SCRIPTABLE void Fullscreen(bool on, const QString &app);
    Q_SCRIPTABLE void Quit();

private:
    Shell *m_shell;
    Notifications *m_notifications;
    Agents *m_agents;
};
