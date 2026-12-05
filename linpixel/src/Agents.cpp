#include "Agents.h"
#include "Config.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QVersionNumber>
#include <unistd.h>

static qint64 nowMs() { return QDateTime::currentMSecsSinceEpoch(); }

static const QStringList kHookEvents = {"SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse",
                                        "Notification", "Stop", "SessionEnd"};

Agents::Agents(QObject *parent)
    : QObject(parent)
    , m_net(new QNetworkAccessManager(this))
{
    checkHooks();
    m_alive.setInterval(15000);
    m_alive.setTimerType(Qt::VeryCoarseTimer);
    connect(&m_alive, &QTimer::timeout, this, &Agents::checkAlive);
    m_usageTimer.setTimerType(Qt::VeryCoarseTimer);
    connect(&m_usageTimer, &QTimer::timeout, this, [this] { refreshUsage(false); });
    m_usageTimer.start(std::max(2, Config::instance()->value("usageRefreshMin").toInt()) * 60000);
    QTimer::singleShot(3000, this, [this] { refreshUsage(false); });
}

bool Agents::claudeInstalled() const
{
    return !QStandardPaths::findExecutable("claude").isEmpty() || QFileInfo::exists(QDir::homePath() + "/.claude");
}

QString Agents::settingsPath() const
{
    const QString dir = qEnvironmentVariable("CLAUDE_CONFIG_DIR", QDir::homePath() + "/.claude");
    return dir + "/settings.json";
}

// ---------------------------------------------------------------- CLI side

static int parentOf(int pid, QString *comm)
{
    QFile f(QString("/proc/%1/stat").arg(pid));
    if (!f.open(QIODevice::ReadOnly))
        return 0;
    const QByteArray s = f.readAll();
    const int open = s.indexOf('('), close = s.lastIndexOf(')');
    if (comm)
        *comm = QString::fromUtf8(s.mid(open + 1, close - open - 1));
    return s.mid(close + 2).split(' ').value(1).toInt();
}

QString Agents::hookLine(const QByteArray &stdinJson)
{
    const QJsonObject e = QJsonDocument::fromJson(stdinJson).object();
    QString message = e.value("message").toString();
    const QString tool = e.value("tool_name").toString();
    if (tool == "AskUserQuestion") {
        const QJsonArray qs = e.value("tool_input").toObject().value("questions").toArray();
        if (!qs.isEmpty())
            message = qs.first().toObject().value("question").toString();
    }
    if (message.size() > 200)
        message = message.left(200) + "…";

    // Ancestors: the agent itself (claude / node) and the terminal that hosts it, for "Show".
    QJsonArray pids;
    int agentPid = 0;
    int pid = int(getppid());
    for (int hop = 0; hop < 12 && pid > 1; ++hop) {
        QString comm;
        const int parent = parentOf(pid, &comm);
        pids.append(pid);
        if (!agentPid && (comm == "claude" || comm == "node" || comm.startsWith("claude")))
            agentPid = pid;
        pid = parent;
    }
    QJsonObject out{{"event", e.value("hook_event_name").toString()},
                    {"session", e.value("session_id").toString()},
                    {"cwd", e.value("cwd").toString()},
                    {"tool", tool},
                    {"message", message},
                    {"type", e.value("notification_type").toString()},
                    {"prompt", e.value("prompt").toString().left(160)},
                    {"pid", agentPid},
                    {"pids", pids}};
    return QString::fromUtf8(QJsonDocument(out).toJson(QJsonDocument::Compact));
}

// ---------------------------------------------------------------- sessions

static QString firstLine(QString s, int max)
{
    s = s.trimmed().section('\n', 0, 0).simplified();
    return s.size() > max ? s.left(max - 1) + "…" : s;
}

void Agents::ingest(const QString &json)
{
    const QJsonObject o = QJsonDocument::fromJson(json.toUtf8()).object();
    const QString id = o.value("session").toString();
    const QString event = o.value("event").toString();
    if (id.isEmpty() || event.isEmpty())
        return;
    if (event == "SessionEnd") {
        if (m_sessions.remove(id))
            emit sessionsChanged();
        if (m_sessions.isEmpty())
            m_alive.stop();
        return;
    }
    const bool isNew = !m_sessions.contains(id);
    Session &s = m_sessions[id];
    if (isNew) {
        s.id = id;
        s.started = nowMs();
    }
    s.updated = nowMs();
    if (!o.value("cwd").toString().isEmpty())
        s.cwd = o.value("cwd").toString();
    if (o.value("pid").toInt() > 0)
        s.pid = o.value("pid").toInt();
    if (!o.value("pids").toArray().isEmpty())
        s.pids = o.value("pids").toArray().toVariantList();

    const QString before = s.status;
    QString status = s.status;
    const QString tool = o.value("tool").toString();
    if (event == "SessionStart") {
        status = "idle";
    } else if (event == "UserPromptSubmit") {
        status = "working";
        s.message.clear();
        const QString prompt = o.value("prompt").toString();
        if (s.title.isEmpty() && !prompt.trimmed().isEmpty() && !prompt.startsWith('/'))
            s.title = firstLine(prompt, 70);
    } else if (event == "PreToolUse") {
        if (tool == "AskUserQuestion") {
            status = "waiting";
            s.message = o.value("message").toString();
        } else {
            status = "working";
            s.tool = tool;
        }
    } else if (event == "PostToolUse") {
        status = "working";
        s.message.clear();
    } else if (event == "Notification") {
        const QString type = o.value("type").toString();
        if (type == "idle_prompt") {
            if (status == "working")
                status = "done";
        } else {
            status = "waiting";
            s.message = o.value("message").toString();
        }
    } else if (event == "Stop") {
        status = "done";
        s.tool.clear();
    }
    if (status != before) {
        s.status = status;
        s.statusSince = nowMs();
        const QString title = s.title.isEmpty() ? QFileInfo(s.cwd).fileName() : s.title;
        const QString project = QFileInfo(s.cwd).fileName();
        if (status == "waiting")
            emit attention(project.isEmpty() ? title : project, "waiting", s.message.isEmpty() ? "Claude needs you" : s.message);
        else if (status == "done" && before == "working")
            emit attention(project.isEmpty() ? title : project, "done", "Finished");
    }
    if (!m_alive.isActive())
        m_alive.start();
    emit sessionsChanged();
}

QVariantList Agents::sessions() const
{
    QList<Session> list = m_sessions.values();
    // Needs-you first, then working, then the rest by recency.
    auto rank = [](const QString &st) { return st == "waiting" ? 0 : st == "working" ? 1 : st == "idle" ? 2 : 3; };
    std::sort(list.begin(), list.end(), [&](const Session &a, const Session &b) {
        if (rank(a.status) != rank(b.status))
            return rank(a.status) < rank(b.status);
        return a.updated > b.updated;
    });
    QVariantList out;
    for (const Session &s : list) {
        const QString project = QFileInfo(s.cwd).fileName();
        out << QVariantMap{{"id", s.id}, {"title", s.title.isEmpty() ? project : s.title}, {"project", project},
                           {"cwd", s.cwd}, {"status", s.status}, {"message", s.message}, {"tool", s.tool},
                           {"since", s.statusSince}, {"started", s.started}, {"canFocus", !s.pids.isEmpty()}};
    }
    return out;
}

int Agents::working() const
{
    int n = 0;
    for (const Session &s : m_sessions)
        n += s.status == "working";
    return n;
}

int Agents::waiting() const
{
    int n = 0;
    for (const Session &s : m_sessions)
        n += s.status == "waiting";
    return n;
}

void Agents::checkAlive()
{
    bool changed = false;
    const qint64 now = nowMs();
    for (auto it = m_sessions.begin(); it != m_sessions.end();) {
        const bool dead = it->pid > 0 && !QFileInfo::exists(QString("/proc/%1").arg(it->pid));
        const bool stale = it->status == "done" && now - it->statusSince > 3LL * 3600 * 1000;
        if (dead || stale) {
            it = m_sessions.erase(it);
            changed = true;
        } else {
            ++it;
        }
    }
    if (m_sessions.isEmpty())
        m_alive.stop();
    if (changed)
        emit sessionsChanged();
}

void Agents::focus(const QString &session)
{
    auto it = m_sessions.constFind(session);
    if (it != m_sessions.constEnd())
        emit focusRequested(it->pids);
}

void Agents::forget(const QString &session)
{
    if (m_sessions.remove(session))
        emit sessionsChanged();
}

void Agents::clearDone()
{
    bool changed = false;
    for (auto it = m_sessions.begin(); it != m_sessions.end();)
        if (it->status == "done" || it->status == "idle") {
            it = m_sessions.erase(it);
            changed = true;
        } else {
            ++it;
        }
    if (changed)
        emit sessionsChanged();
}

// ---------------------------------------------------------------- hooks in ~/.claude/settings.json

static bool isOurs(const QJsonObject &hook)
{
    return hook.value("command").toString().contains("linpixel agent");
}

void Agents::checkHooks()
{
    QFile f(settingsPath());
    bool found = false;
    if (f.open(QIODevice::ReadOnly)) {
        const QJsonObject hooks = QJsonDocument::fromJson(f.readAll()).object().value("hooks").toObject();
        for (const QJsonValue &group : hooks.value("Stop").toArray())
            for (const QJsonValue &h : group.toObject().value("hooks").toArray())
                found = found || isOurs(h.toObject());
    }
    if (found != m_hooksInstalled) {
        m_hooksInstalled = found;
        emit hooksChanged();
    }
}

static QJsonObject stripOurs(QJsonObject hooks)
{
    for (const QString &event : hooks.keys()) {
        QJsonArray groups;
        for (const QJsonValue &g : hooks.value(event).toArray()) {
            QJsonObject group = g.toObject();
            QJsonArray kept;
            for (const QJsonValue &h : group.value("hooks").toArray())
                if (!isOurs(h.toObject()))
                    kept.append(h);
            if (!kept.isEmpty()) {
                group["hooks"] = kept;
                groups.append(group);
            }
        }
        if (groups.isEmpty())
            hooks.remove(event);
        else
            hooks[event] = groups;
    }
    return hooks;
}

static bool writeSettings(const QString &path, const QJsonObject &root)
{
    QDir().mkpath(QFileInfo(path).absolutePath());
    if (QFileInfo::exists(path) && !QFileInfo::exists(path + ".linpixel-backup"))
        QFile::copy(path, path + ".linpixel-backup");
    QSaveFile f(path);
    if (!f.open(QIODevice::WriteOnly))
        return false;
    f.write(QJsonDocument(root).toJson(QJsonDocument::Indented));
    return f.commit();
}

bool Agents::installHooks(const QString &executable)
{
    QJsonObject root;
    QFile f(settingsPath());
    if (f.open(QIODevice::ReadOnly)) {
        QJsonParseError err;
        const QJsonDocument doc = QJsonDocument::fromJson(f.readAll(), &err);
        if (err.error != QJsonParseError::NoError && f.size() > 0)
            return false; // never overwrite a file we cannot read
        root = doc.object();
        f.close();
    }
    QJsonObject hooks = stripOurs(root.value("hooks").toObject());
    const QString cmd = executable.contains(' ') ? "\"" + executable + "\" agent" : executable + " agent";
    for (const QString &event : kHookEvents) {
        QJsonArray groups = hooks.value(event).toArray();
        groups.append(QJsonObject{{"hooks", QJsonArray{QJsonObject{{"type", "command"}, {"command", cmd}, {"timeout", 5}}}}});
        hooks[event] = groups;
    }
    root["hooks"] = hooks;
    const bool ok = writeSettings(settingsPath(), root);
    checkHooks();
    return ok;
}

bool Agents::removeHooks()
{
    QFile f(settingsPath());
    if (!f.open(QIODevice::ReadOnly))
        return true;
    QJsonObject root = QJsonDocument::fromJson(f.readAll()).object();
    f.close();
    const QJsonObject hooks = stripOurs(root.value("hooks").toObject());
    if (hooks.isEmpty())
        root.remove("hooks");
    else
        root["hooks"] = hooks;
    const bool ok = writeSettings(settingsPath(), root);
    checkHooks();
    return ok;
}

// ---------------------------------------------------------------- usage limits

static QString cliVersion()
{
    const QStringList versions = QDir(QDir::homePath() + "/.local/share/claude/versions").entryList(QDir::Dirs | QDir::Files | QDir::NoDotAndDotDot, QDir::Name);
    QString best;
    for (const QString &v : versions)
        if (QRegularExpression(R"(^\d+\.\d+\.\d+$)").match(v).hasMatch() && QVersionNumber::fromString(v) > QVersionNumber::fromString(best))
            best = v;
    return best.isEmpty() ? QStringLiteral("2.1.330") : best;
}

void Agents::refreshUsage(bool force)
{
    if (!force && m_usageCheckedAt && nowMs() - m_usageCheckedAt < 90000)
        return;
    // Only talk to the usage API when the Agents tab is turned on.
    if (!Config::instance()->value("tabs").toStringList().contains("agents"))
        return;
    const QString dir = qEnvironmentVariable("CLAUDE_CONFIG_DIR", QDir::homePath() + "/.claude");
    QFile f(dir + "/.credentials.json");
    auto fail = [this](const QString &msg) {
        m_usageState = "unavailable";
        m_usageMessage = msg;
        m_usageCheckedAt = nowMs();
        emit usageChanged();
    };
    if (!f.open(QIODevice::ReadOnly))
        return fail("Not signed in to Claude Code");
    const QJsonObject oauth = QJsonDocument::fromJson(f.readAll()).object().value("claudeAiOauth").toObject();
    const QString token = oauth.value("accessToken").toString();
    if (token.isEmpty())
        return fail("Signed in without a subscription");
    QString plan = oauth.value("subscriptionType").toString();
    if (!plan.isEmpty())
        plan[0] = plan[0].toUpper();
    const auto tier = QRegularExpression(R"((\d+)x)").match(oauth.value("rateLimitTier").toString());
    if (tier.hasMatch() && !plan.isEmpty())
        plan += " " + tier.captured(0);

    m_usageState = m_usage.isEmpty() ? "loading" : m_usageState;
    emit usageChanged();

    QNetworkRequest req(QUrl("https://api.anthropic.com/api/oauth/usage"));
    req.setRawHeader("Authorization", "Bearer " + token.toUtf8());
    req.setRawHeader("anthropic-beta", "oauth-2025-04-20");
    req.setHeader(QNetworkRequest::UserAgentHeader, QString("claude-cli/%1 (external, cli)").arg(cliVersion()));
    req.setTransferTimeout(20000);
    QNetworkReply *reply = m_net->get(req);
    connect(reply, &QNetworkReply::finished, this, [this, reply, plan, fail] {
        reply->deleteLater();
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        if (status == 401 || status == 403)
            return fail("Sign-in expired. Open Claude Code to refresh it.");
        if (status == 429)
            return fail("Rate limited, will retry later");
        if (reply->error() != QNetworkReply::NoError)
            return fail(status ? QString("Usage endpoint returned HTTP %1").arg(status) : QString("Offline"));
        const QJsonObject root = QJsonDocument::fromJson(reply->readAll()).object();
        static const QList<QPair<QString, QString>> windows = {
            {"five_hour", "Current session"}, {"seven_day", "Weekly"}, {"seven_day_opus", "Weekly · Opus"}, {"seven_day_sonnet", "Weekly · Sonnet"}};
        QVariantList list;
        for (const auto &[key, label] : windows) {
            const QJsonObject w = root.value(key).toObject();
            if (!w.value("utilization").isDouble())
                continue;
            const QDateTime resets = QDateTime::fromString(w.value("resets_at").toString(), Qt::ISODateWithMs);
            list << QVariantMap{{"key", key}, {"label", label}, {"percent", std::clamp(w.value("utilization").toDouble(), 0.0, 100.0)},
                                {"resets", resets.isValid() ? resets.toMSecsSinceEpoch() : 0}};
        }
        if (list.isEmpty())
            return fail("Unexpected response from the usage endpoint");
        m_usage = list;
        m_plan = plan;
        m_usageState = "ok";
        m_usageMessage.clear();
        m_usageCheckedAt = nowMs();
        emit usageChanged();
    });
}
