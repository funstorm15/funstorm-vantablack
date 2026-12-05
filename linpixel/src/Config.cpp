#include "Config.h"
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QStandardPaths>

static Config *s_instance = nullptr;

Config::Config(QObject *parent)
    : QQmlPropertyMap(this, parent)
{
    s_instance = this;
    m_saveTimer.setSingleShot(true);
    m_saveTimer.setInterval(500);
    connect(&m_saveTimer, &QTimer::timeout, this, &Config::save);
    load();
    connect(this, &QQmlPropertyMap::valueChanged, this, [this](const QString &key, const QVariant &) {
        m_saveTimer.start();
        emit settingChanged(key);
    });
}

Config::~Config()
{
    if (m_saveTimer.isActive())
        save();
    s_instance = nullptr;
}

Config *Config::instance() { return s_instance; }

QVariantMap Config::defaults() const
{
    return {
        // Notch
        {"shape", "island"},           // notch (attached to the top edge) | island (floating)
        {"screen", ""},                // output name, empty = primary
        {"openOn", "hover"},           // hover | click
        {"hoverDelay", 60},
        {"leaveDelay", 450},
        {"nightLightOff", false},     // remembered Night Light pause (KWin drops it when linPixel restarts)
        {"launcherRecent", QStringList{}},  // launcher: last launched apps, newest first
        {"launcherCounts", QVariantMap{}},  // launcher: launches per app id
        {"pinned", false},
        {"fullscreenMode", "glass"},  // glass | hide | normal: what the collapsed notch does over fullscreen apps
        {"pillContent", "status"},    // status | clock | stats | none  (collapsed notch style)
        {"showVisualizer", true},
        {"showLyricsInPill", false},
        {"lastTab", "home"},
        {"reopenLastTab", true},
        // Appearance
        {"theme", "vantaglass"},
        {"accent", ""},                // empty = theme accent / album color
        {"albumTint", true},
        {"blur", true},
        {"scale", 0.9},
        {"reduceMotion", false},
        // Modules (tabs shown in the panel, in order)
        {"tabs", QStringList{"home", "controls", "media", "clipboard", "files", "agents", "notifications"}},
        // Peeks
        {"peekNotifications", true},
        {"peekVolume", true},
        {"peekTrack", true},
        {"peekAgents", true},
        {"peekSeconds", 4},
        // Notifications
        {"mirrorDesktopNotifications", true},
        {"notchOnly", true},
        {"quietSystem", true},           // hide Plasma OSD popups (shown in the notch) and mute event sounds             // hide Plasma's own popups while linPixel shows them
        {"mutedApps", QStringList{}},
        // Clipboard
        {"clipboardEnabled", true},
        {"clipboardMax", 60},
        {"clipboardPersist", false},
        // Media
        {"lyricsEnabled", true},
        {"ignoredPlayers", QStringList{"kdeconnect"}},
        {"adMute", true},              // mute Spotify while it plays an ad
        {"adSound", true},             // ...and play a soft waiting tune instead
        {"adSoundVolume", 0.35},
        {"adSoundFile", ""},           // custom .wav, empty = built-in tune
        // Agents
        {"agentSounds", true},
        {"usageRefreshMin", 10},
        // Weather
        {"weatherCity", "London"},
        {"weatherLat", 51.5072},
        {"weatherLon", -0.1276},
        {"weatherUnit", "celsius"},
        // Timer
        {"timerMinutes", 25},
        // General
        {"autostart", true},
        {"firstRun", false},
    };
}

QString Config::configDir()
{
    QString d = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/linpixel";
    QDir().mkpath(d);
    return d;
}

QString Config::dataDir()
{
    QString d = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/linpixel";
    QDir().mkpath(d);
    return d;
}

QString Config::cacheDir()
{
    QString d = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + "/linpixel";
    QDir().mkpath(d);
    return d;
}

void Config::load()
{
    const QVariantMap defs = defaults();
    QVariantMap saved;
    QFile f(configDir() + "/config.json");
    if (f.open(QIODevice::ReadOnly))
        saved = QJsonDocument::fromJson(f.readAll()).object().toVariantMap();
    for (auto it = defs.cbegin(); it != defs.cend(); ++it) {
        QVariant v = saved.value(it.key(), it.value());
        // Keep list types as string lists so QML sees arrays of strings.
        if (it.value().typeId() == QMetaType::QStringList)
            v = v.toStringList();
        insert(it.key(), v);
    }
}

void Config::save()
{
    QJsonObject o;
    for (const QString &k : keys())
        o.insert(k, QJsonValue::fromVariant(value(k)));
    QSaveFile f(configDir() + "/config.json");
    if (!f.open(QIODevice::WriteOnly))
        return;
    f.write(QJsonDocument(o).toJson(QJsonDocument::Indented));
    f.commit();
}

void Config::set(const QString &key, const QVariant &v)
{
    if (value(key) == v)
        return;
    insert(key, v); // updates QML bindings; valueChanged is only for QML-side writes
    m_saveTimer.start();
    emit settingChanged(key);
}

QVariant Config::get(const QString &key, const QVariant &fallback) const
{
    return contains(key) ? value(key) : fallback;
}

void Config::resetAll()
{
    const QVariantMap defs = defaults();
    for (auto it = defs.cbegin(); it != defs.cend(); ++it)
        set(it.key(), it.value());
}
