#include "Bridge.h"
#include "Agents.h"
#include "Notifications.h"
#include "Shell.h"

void Bridge::Toggle(const QString &tab) { emit m_shell->toggleRequested(tab); }
void Bridge::ToggleLauncher() { emit m_shell->launcherRequested(); }
void Bridge::OpenSettings() { emit m_shell->settingsRequested(); }
void Bridge::Notify(const QString &json) { m_notifications->post(json); }
void Bridge::AgentEvent(const QString &json) { m_agents->ingest(json); }
void Bridge::Fullscreen(bool on, const QString &app) { m_shell->setFullscreen(on, app); }
void Bridge::Quit() { m_shell->quit(); }
