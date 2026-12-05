#include "Apps.h"
#include "Config.h"

#include <QDir>
#include <QFile>
#include <QFileSystemWatcher>
#include <QLocale>
#include <QProcess>
#include <QStandardPaths>
#include <QTextStream>
#include <QTimer>
#include <algorithm>

// Freedesktop main categories, folded into the launcher's chips.
static QString mainCategory(const QStringList &cats)
{
    static const QList<QPair<QString, QString>> map = {
        {"Development", "Development"}, {"Game", "Games"}, {"Graphics", "Graphics"},
        {"Network", "Internet"}, {"AudioVideo", "Media"}, {"Audio", "Media"}, {"Video", "Media"},
        {"Office", "Office"}, {"Education", "Education"}, {"Science", "Education"},
        {"Settings", "System"}, {"System", "System"}, {"Utility", "Utilities"},
    };
    for (const auto &m : map)
        if (cats.contains(m.first))
            return m.second;
    return QStringLiteral("Other");
}

static QStringList appDirs()
{
    QStringList dirs = QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation);
    dirs << QDir::homePath() + "/.local/share/flatpak/exports/share/applications"
         << "/var/lib/flatpak/exports/share/applications";
    dirs.removeDuplicates();
    return dirs;
}

Apps::Apps(QObject *parent) : QObject(parent)
{
    auto *watcher = new QFileSystemWatcher(this);
    for (const QString &d : appDirs())
        if (QDir(d).exists())
            watcher->addPath(d);
    auto *debounce = new QTimer(this);
    debounce->setSingleShot(true);
    debounce->setInterval(1500);
    connect(debounce, &QTimer::timeout, this, &Apps::reload);
    connect(watcher, &QFileSystemWatcher::directoryChanged, debounce, qOverload<>(&QTimer::start));
    reload();
}

void Apps::reload()
{
    const QString desktop = qEnvironmentVariable("XDG_CURRENT_DESKTOP", "KDE");
    const QStringList desktops = desktop.split(':');
    const QString lang = QLocale().name();          // e.g. ru_RU
    const QString lang2 = lang.section('_', 0, 0);  // ru
    QHash<QString, QVariantMap> byId;               // earlier dirs win (user overrides system)
    for (const QString &dir : appDirs()) {
        const QFileInfoList files = QDir(dir).entryInfoList({"*.desktop"}, QDir::Files);
        for (const QFileInfo &fi : files) {
            const QString id = fi.fileName();
            if (byId.contains(id))
                continue;
            QFile f(fi.filePath());
            if (!f.open(QIODevice::ReadOnly | QIODevice::Text))
                continue;
            QTextStream in(&f);
            bool main = false;
            QHash<QString, QString> kv;
            while (!in.atEnd()) {
                const QString line = in.readLine().trimmed();
                if (line.startsWith('[')) {
                    if (main)
                        break; // only the [Desktop Entry] group
                    main = line == "[Desktop Entry]";
                    continue;
                }
                if (!main || line.isEmpty() || line.startsWith('#'))
                    continue;
                const int eq = line.indexOf('=');
                if (eq > 0)
                    kv.insert(line.left(eq).trimmed(), line.mid(eq + 1).trimmed());
            }
            auto loc = [&](const QString &k) {
                for (const QString &l : {lang, lang2})
                    if (kv.contains(k + '[' + l + ']'))
                        return kv.value(k + '[' + l + ']');
                return kv.value(k);
            };
            QVariantMap app;
            app["id"] = id;
            byId.insert(id, app); // remember the id even when hidden, so a user override can hide a system entry
            if (kv.value("Type") != "Application" || kv.value("NoDisplay") == "true" || kv.value("Hidden") == "true"
                || loc("Name").isEmpty())
                continue;
            const QStringList only = kv.value("OnlyShowIn").split(';', Qt::SkipEmptyParts);
            const QStringList notIn = kv.value("NotShowIn").split(';', Qt::SkipEmptyParts);
            bool shown = only.isEmpty();
            for (const QString &d : desktops) {
                if (only.contains(d))
                    shown = true;
                if (notIn.contains(d))
                    shown = false;
            }
            if (!shown)
                continue;
            const QStringList cats = kv.value("Categories").split(';', Qt::SkipEmptyParts);
            app["name"] = loc("Name");
            app["generic"] = loc("GenericName");
            app["comment"] = loc("Comment");
            app["keywords"] = loc("Keywords");
            app["exec"] = kv.value("Exec").section(' ', 0, 0).section('/', -1);
            app["icon"] = kv.value("Icon");
            app["category"] = mainCategory(cats);
            app["path"] = fi.filePath();
            app["ok"] = true;
            byId.insert(id, app);
        }
    }
    QVariantList list;
    QSet<QString> cats;
    for (const QVariantMap &a : std::as_const(byId)) {
        if (!a.value("ok").toBool())
            continue;
        list << a;
        cats.insert(a.value("category").toString());
    }
    std::sort(list.begin(), list.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value("name").toString().localeAwareCompare(b.toMap().value("name").toString()) < 0;
    });
    static const QStringList order = {"Internet", "Media", "Development", "Graphics", "Office", "Education", "Games", "Utilities", "System", "Other"};
    m_categories.clear();
    for (const QString &c : order)
        if (cats.contains(c))
            m_categories << c;
    m_all = list;
    emit changed();
    emit recentChanged();
}

QStringList Apps::recent() const
{
    return Config::instance() ? Config::instance()->get("launcherRecent").toStringList() : QStringList{};
}

QVariantList Apps::filter(const QString &query, const QString &category) const
{
    const QString q = query.trimmed();
    QVariantList out;
    if (!q.isEmpty()) {
        // Ranked: name prefix, word prefix, then anywhere in name/generic/keywords/exec.
        QList<QPair<int, QVariant>> ranked;
        const QVariantMap counts = Config::instance() ? Config::instance()->get("launcherCounts").toMap() : QVariantMap{};
        for (const QVariant &v : m_all) {
            const QVariantMap a = v.toMap();
            const QString name = a.value("name").toString();
            int score = -1;
            if (name.startsWith(q, Qt::CaseInsensitive))
                score = 300;
            else if (name.contains(' ' + q, Qt::CaseInsensitive))
                score = 200;
            else if (name.contains(q, Qt::CaseInsensitive))
                score = 150;
            else if (a.value("generic").toString().contains(q, Qt::CaseInsensitive) || a.value("exec").toString().contains(q, Qt::CaseInsensitive))
                score = 100;
            else if (a.value("keywords").toString().contains(q, Qt::CaseInsensitive) || a.value("comment").toString().contains(q, Qt::CaseInsensitive))
                score = 50;
            if (score < 0)
                continue;
            score += std::min(40, counts.value(a.value("id").toString()).toInt());
            ranked << qMakePair(score, v);
        }
        std::stable_sort(ranked.begin(), ranked.end(), [](const auto &a, const auto &b) { return a.first > b.first; });
        for (const auto &r : ranked)
            out << r.second;
        return out;
    }
    if (category == "recent") {
        const QStringList rec = recent();
        for (const QString &id : rec)
            for (const QVariant &v : m_all)
                if (v.toMap().value("id").toString() == id) {
                    out << v;
                    break;
                }
        return out;
    }
    for (const QVariant &v : m_all)
        if (category.isEmpty() || v.toMap().value("category").toString() == category)
            out << v;
    return out;
}

void Apps::launch(const QString &id)
{
    for (const QVariant &v : std::as_const(m_all)) {
        const QVariantMap a = v.toMap();
        if (a.value("id").toString() != id)
            continue;
        // KIO starts it in its own systemd scope, with terminal/StartupNotify handling.
        if (!QProcess::startDetached("kioclient", {"exec", a.value("path").toString()}))
            QProcess::startDetached("gtk-launch", {id});
        if (auto *cfg = Config::instance()) {
            QStringList rec = cfg->get("launcherRecent").toStringList();
            rec.removeAll(id);
            rec.prepend(id);
            while (rec.size() > 10)
                rec.removeLast();
            cfg->set("launcherRecent", rec);
            QVariantMap counts = cfg->get("launcherCounts").toMap();
            counts[id] = counts.value(id).toInt() + 1;
            cfg->set("launcherCounts", counts);
        }
        emit recentChanged();
        emit launched();
        return;
    }
}
