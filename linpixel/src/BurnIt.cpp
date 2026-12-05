#include "BurnIt.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QStandardPaths>

static QString runtimeBase()
{
    const QString xdg = qEnvironmentVariable("XDG_RUNTIME_DIR");
    return xdg.isEmpty() ? QStringLiteral("/tmp/burnit-runtime") : xdg + QStringLiteral("/burnit");
}

static QString configPath()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/burnit/config.toml");
}

// The sandbox's init process still running = the session is alive (a crashed session leaves
// a stale state file behind until `burnit sweep`).
static bool pidAlive(qint64 pid)
{
    return pid > 0 && QFileInfo::exists(QStringLiteral("/proc/%1").arg(pid));
}

BurnIt::BurnIt(QObject *parent)
    : QObject(parent)
{
    findBinary();
    readProfiles();
    m_poll.setInterval(2000);
    connect(&m_poll, &QTimer::timeout, this, &BurnIt::scan);
    m_poll.start();
    scan();
}

void BurnIt::findBinary()
{
    // The notch often runs with a minimal PATH (systemd user unit), so look in the usual
    // per-user install places too.
    QString bin = QStandardPaths::findExecutable(QStringLiteral("burnit"));
    const QString home = QDir::homePath();
    for (const QString &p : {home + "/.local/bin/burnit", home + "/.cargo/bin/burnit", QStringLiteral("/usr/bin/burnit")})
        if (bin.isEmpty() && QFileInfo(p).isExecutable())
            bin = p;
    if (bin != m_bin) {
        m_bin = bin;
        emit availableChanged();
    }
}

void BurnIt::readProfiles()
{
    QStringList profiles;
    QString def;
    QFile f(configPath());
    if (f.open(QIODevice::ReadOnly | QIODevice::Text)) {
        static const QRegularExpression sec(QStringLiteral("^\\s*\\[profiles\\.([A-Za-z0-9_-]+)\\]"));
        static const QRegularExpression defRe(QStringLiteral("^\\s*default_profile\\s*=\\s*\"([^\"]+)\""));
        while (!f.atEnd()) {
            const QString line = QString::fromUtf8(f.readLine());
            if (auto m = sec.match(line); m.hasMatch())
                profiles << m.captured(1);
            else if (auto d = defRe.match(line); d.hasMatch())
                def = d.captured(1);
        }
    }
    if (profiles.isEmpty())
        profiles = {QStringLiteral("ctf"), QStringLiteral("browse"), QStringLiteral("dev")};
    if (def.isEmpty() || !profiles.contains(def))
        def = profiles.first();
    if (profiles != m_profiles || def != m_defaultProfile) {
        m_profiles = profiles;
        m_defaultProfile = def;
        emit profilesChanged();
    }
}

void BurnIt::refresh()
{
    findBinary();
    readProfiles();
    scan();
    updateSizes();
}

void BurnIt::scan()
{
    QDir dir(runtimeBase() + QStringLiteral("/state"));
    QList<QVariantMap> list;
    const auto files = dir.entryInfoList({QStringLiteral("burn-*.json")}, QDir::Files);
    for (const QFileInfo &fi : files) {
        QFile f(fi.absoluteFilePath());
        if (!f.open(QIODevice::ReadOnly))
            continue;
        const QJsonObject o = QJsonDocument::fromJson(f.readAll()).object();
        if (o.isEmpty())
            continue;
        const qint64 pid = o.value("sandbox_pid").toInteger();
        if (!pidAlive(pid))
            continue;
        QVariantMap s;
        s["id"] = o.value("id").toString();
        s["profile"] = o.value("profile").toString();
        s["storage"] = o.value("storage").toString();
        s["identity"] = o.value("identity").toString();
        s["upper"] = o.value("upper_dir").toString();
        // chrono writes nanoseconds ("...52.006093749Z"); keep milliseconds for Qt's ISO parser.
        QString ts = o.value("created_at").toString();
        static const QRegularExpression frac(QStringLiteral("(\\.\\d{3})\\d+"));
        ts.replace(frac, QStringLiteral("\\1"));
        s["created"] = QDateTime::fromString(ts, Qt::ISODateWithMs).toMSecsSinceEpoch();
        s["aliases"] = o.value("aliases").toArray().size();
        s["size"] = m_sizes.value(s["id"].toString(), -1);
        list << s;
    }
    std::sort(list.begin(), list.end(), [](const QVariantMap &a, const QVariantMap &b) {
        return a.value("created").toLongLong() > b.value("created").toLongLong();
    });

    QVariantList out;
    QString snap;
    for (const auto &s : std::as_const(list)) {
        out << s;
        snap += s.value("id").toString() + s.value("identity").toString() + QString::number(s.value("size").toLongLong()) + ';';
    }
    if (snap != m_snapshot) {
        m_snapshot = snap;
        m_sessions = out;
        emit sessionsChanged();
    }
    // Disk use: every ~10 s while something is running.
    if (!out.isEmpty() && ++m_sizeTick % 5 == 1)
        updateSizes();
    if (out.isEmpty())
        m_sizeTick = 0;
}

void BurnIt::updateSizes()
{
    if (m_sessions.isEmpty() || (m_du && m_du->state() != QProcess::NotRunning))
        return;
    QStringList dirs, ids;
    for (const QVariant &v : std::as_const(m_sessions)) {
        const QVariantMap s = v.toMap();
        if (QFileInfo::exists(s.value("upper").toString())) {
            dirs << s.value("upper").toString();
            ids << s.value("id").toString();
        }
    }
    if (dirs.isEmpty())
        return;
    if (!m_du) {
        m_du = new QProcess(this);
        m_du->setProcessChannelMode(QProcess::SeparateChannels);
    }
    disconnect(m_du, nullptr, this, nullptr);
    connect(m_du, &QProcess::finished, this, [this, ids, dirs] {
        const QStringList lines = QString::fromUtf8(m_du->readAllStandardOutput()).split('\n', Qt::SkipEmptyParts);
        for (const QString &l : lines) {
            const qsizetype tab = l.indexOf('\t');
            const qsizetype i = dirs.indexOf(l.mid(tab + 1));
            if (tab > 0 && i >= 0)
                m_sizes[ids[i]] = l.left(tab).toLongLong();
        }
        m_snapshot = QStringLiteral("\x01"); // force a refresh with the new sizes
        scan();
    });
    m_du->start(QStringLiteral("du"), QStringList{QStringLiteral("-sb")} + dirs);
}

QString BurnIt::idOrCurrent(const QString &id) const
{
    return id.isEmpty() ? current().value("id").toString() : id;
}

void BurnIt::setBusy(const QString &b)
{
    if (b != m_busy) {
        m_busy = b;
        emit busyChanged();
    }
}

void BurnIt::setError(const QString &e)
{
    if (e != m_error) {
        m_error = e;
        emit errorChanged();
    }
}

void BurnIt::run(const QString &busy, const QStringList &args, std::function<void(int, const QString &)> done)
{
    findBinary();
    if (m_bin.isEmpty()) {
        setError(QStringLiteral("burnit is not installed"));
        return;
    }
    if (!m_busy.isEmpty())
        return;
    setError({});
    setBusy(busy);
    auto *p = new QProcess(this);
    p->setProcessChannelMode(QProcess::MergedChannels);
    // burn-it runs systemd-run/bwrap/konsole/firefox: give it the usual user PATH.
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    const QString home = QDir::homePath();
    env.insert("PATH", home + "/.local/bin:" + home + "/.cargo/bin:" + env.value("PATH", "/usr/local/bin:/usr/bin:/bin"));
    p->setProcessEnvironment(env);
    connect(p, &QProcess::finished, this, [this, p, done](int code, QProcess::ExitStatus st) {
        const QString out = QString::fromUtf8(p->readAll()).trimmed();
        p->deleteLater();
        setBusy({});
        const int rc = st == QProcess::NormalExit ? code : -1;
        if (rc != 0) {
            // anyhow prints "Error: ..." as the last line(s)
            QString msg = out.section('\n', -1).trimmed();
            if (msg.startsWith("Error: "))
                msg = msg.mid(7);
            setError(msg.isEmpty() ? QStringLiteral("burnit failed (%1)").arg(rc) : msg);
        }
        done(rc, out);
        m_snapshot = QStringLiteral("\x01"); // never equal to a real snapshot: forces a refresh
        scan();
    });
    p->start(m_bin, args);
}

void BurnIt::start(const QString &profile)
{
    const QString prof = profile.isEmpty() ? m_defaultProfile : profile;
    // --here: the session's windows open on the desktop you are on, no routing needed.
    run(QStringLiteral("start"), {QStringLiteral("start"), QStringLiteral("--profile"), prof, QStringLiteral("--here")},
        [this, prof](int rc, const QString &out) {
            if (rc != 0)
                return;
            static const QRegularExpression re(QStringLiteral("session '([^']+)'"));
            emit started(re.match(out).captured(1), prof);
        });
}

void BurnIt::burn(const QString &id)
{
    const QString sid = idOrCurrent(id);
    if (sid.isEmpty())
        return;
    run(QStringLiteral("burn"), {QStringLiteral("stop"), sid, QStringLiteral("--yes-burn-all")},
        [this, sid](int rc, const QString &out) {
            if (rc != 0)
                return;
            static const QRegularExpression re(QStringLiteral("\\(([^)]*) across (\\d+) file"));
            const auto m = re.match(out);
            emit burned(sid, m.hasMatch() ? m.captured(1) + " · " + m.captured(2) + " files wiped" : QStringLiteral("Everything wiped"));
        });
}

void BurnIt::keepFiles(const QString &id)
{
    const QString sid = idOrCurrent(id);
    if (sid.isEmpty() || m_bin.isEmpty())
        return;
    // The Airlock is an interactive TUI: run it in a terminal; the session disappears from the
    // notch once it is burned there.
    QStringList term;
    if (!QStandardPaths::findExecutable("konsole").isEmpty())
        term = {QStringLiteral("konsole"), QStringLiteral("--hide-menubar"), QStringLiteral("-p"), QStringLiteral("tabtitle=Burn-It Airlock"), QStringLiteral("-e")};
    else if (!QStandardPaths::findExecutable("kitty").isEmpty())
        term = {QStringLiteral("kitty"), QStringLiteral("-e")};
    else
        term = {QStringLiteral("xterm"), QStringLiteral("-e")};
    QProcess::startDetached(term.first(), term.mid(1) + QStringList{m_bin, QStringLiteral("stop"), sid});
}

void BurnIt::setIdentity(const QString &mode, const QString &id)
{
    const QString sid = idOrCurrent(id);
    if (sid.isEmpty() || (mode != "burner" && mode != "personal"))
        return;
    run(QStringLiteral("identity"), {QStringLiteral("id"), mode, QStringLiteral("--session-id"), sid}, [](int, const QString &) {});
}
