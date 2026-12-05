#include "Media.h"
#include "Config.h"

#include <QCryptographicHash>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QImage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QRegularExpression>
#include <QSaveFile>
#include <QUrl>
#include <QUrlQuery>

static const QString kPath = QStringLiteral("/org/mpris/MediaPlayer2");
static const QString kPlayerIface = QStringLiteral("org.mpris.MediaPlayer2.Player");
static const QString kRootIface = QStringLiteral("org.mpris.MediaPlayer2");
static const QString kProps = QStringLiteral("org.freedesktop.DBus.Properties");
static const QString kPrefix = QStringLiteral("org.mpris.MediaPlayer2.");

static qint64 nowMs() { return QDateTime::currentMSecsSinceEpoch(); }

static QVariantMap toMap(const QVariant &v)
{
    if (v.canConvert<QDBusArgument>())
        return qdbus_cast<QVariantMap>(v.value<QDBusArgument>());
    return v.toMap();
}

static QVariant unwrap(const QVariant &v)
{
    if (v.canConvert<QDBusVariant>())
        return v.value<QDBusVariant>().variant();
    return v;
}

static QStringList toStrings(const QVariant &v)
{
    if (v.canConvert<QDBusArgument>())
        return qdbus_cast<QStringList>(v.value<QDBusArgument>());
    if (v.typeId() == QMetaType::QString)
        return {v.toString()};
    return v.toStringList();
}

Media::Media(QObject *parent)
    : QObject(parent)
    , m_net(new QNetworkAccessManager(this))
{
    auto bus = QDBusConnection::sessionBus();
    bus.connect("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "NameOwnerChanged", this,
                SLOT(onNameOwnerChanged(QString, QString, QString)));
    bus.connect(QString(), kPath, kProps, "PropertiesChanged", this, SLOT(onPropertiesChanged(QDBusMessage)));
    bus.connect(QString(), kPath, kPlayerIface, "Seeked", this, SLOT(onSeeked(QDBusMessage)));

    for (const QString &name : bus.interface()->registeredServiceNames().value())
        if (name.startsWith(kPrefix))
            addPlayer(name);

    m_tick.setInterval(250);
    connect(&m_tick, &QTimer::timeout, this, &Media::tick);
    m_resync.setInterval(4000);
    connect(&m_resync, &QTimer::timeout, this, [this] {
        if (!m_current.isEmpty())
            refreshPosition(m_current);
    });
    connect(Config::instance(), &Config::settingChanged, this, [this](const QString &k) {
        if (k == "ignoredPlayers")
            choosePlayer();
    });
}

bool Media::ignored(const QString &service) const
{
    const QStringList list = Config::instance()->value("ignoredPlayers").toStringList();
    const QString lower = service.toLower();
    for (const QString &i : list)
        if (!i.isEmpty() && lower.contains(i.toLower()))
            return true;
    return false;
}

const Media::Player *Media::cur() const
{
    auto it = m_players.constFind(m_current);
    return it == m_players.constEnd() ? nullptr : &it.value();
}

bool Media::playing() const { auto p = cur(); return p && p->status == "Playing"; }
QString Media::title() const { return cleanTitle(); }
QString Media::artist() const { return cleanArtist(); }
QString Media::album() const { auto p = cur(); return p ? p->meta.value("xesam:album").toString() : QString(); }
qint64 Media::length() const { auto p = cur(); return p ? p->meta.value("mpris:length").toLongLong() / 1000 : 0; }
QString Media::playerName() const { auto p = cur(); return p ? p->identity : QString(); }
bool Media::canNext() const { auto p = cur(); return p && p->canNext; }
bool Media::canPrevious() const { auto p = cur(); return p && p->canPrev; }
bool Media::canSeek() const { auto p = cur(); return p && p->canSeek && length() > 0; }
QString Media::loop() const { auto p = cur(); return p ? p->loop : QString("None"); }
bool Media::shuffle() const { auto p = cur(); return p && p->shuffle; }

QString Media::playerIcon() const
{
    auto p = cur();
    if (!p)
        return "media-playback-start";
    if (!p->desktop.isEmpty())
        return p->desktop.section('/', -1).remove(".desktop");
    return p->service.mid(kPrefix.size()).section('.', 0, 0).toLower();
}

// Browsers report "Artist - Title" as the title with no artist (YouTube and friends).
QString Media::cleanArtist() const
{
    auto p = cur();
    if (!p)
        return {};
    const QString a = toStrings(p->meta.value("xesam:artist")).join(", ");
    if (!a.isEmpty())
        return a;
    const QString t = p->meta.value("xesam:title").toString();
    return t.contains(" - ") ? t.section(" - ", 0, 0).trimmed() : QString();
}

QString Media::cleanTitle() const
{
    auto p = cur();
    if (!p)
        return {};
    QString t = p->meta.value("xesam:title").toString();
    if (toStrings(p->meta.value("xesam:artist")).join("").isEmpty() && t.contains(" - "))
        t = t.section(" - ", 1).trimmed();
    if (t.isEmpty()) {
        const QString url = p->meta.value("xesam:url").toString();
        t = url.isEmpty() ? p->identity : QFileInfo(QUrl(url).path()).completeBaseName();
    }
    return t;
}

QVariantList Media::players() const
{
    QVariantList out;
    for (const Player &p : m_players) {
        if (ignored(p.service))
            continue;
        out << QVariantMap{{"service", p.service}, {"name", p.identity}, {"playing", p.status == "Playing"},
                           {"title", p.meta.value("xesam:title").toString()}};
    }
    return out;
}

// ---------------------------------------------------------------- discovery

void Media::onNameOwnerChanged(const QString &name, const QString &oldOwner, const QString &newOwner)
{
    if (!name.startsWith(kPrefix))
        return;
    if (!oldOwner.isEmpty())
        removePlayer(name);
    if (!newOwner.isEmpty())
        addPlayer(name);
}

void Media::addPlayer(const QString &service)
{
    Player p;
    p.service = service;
    p.owner = QDBusConnection::sessionBus().interface()->serviceOwner(service).value();
    m_players.insert(service, p);
    m_owners.insert(p.owner, service);

    for (const QString &iface : {kRootIface, kPlayerIface}) {
        auto msg = QDBusMessage::createMethodCall(service, kPath, kProps, "GetAll");
        msg << iface;
        auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg, 3000), this);
        connect(w, &QDBusPendingCallWatcher::finished, this, [this, service, iface](QDBusPendingCallWatcher *w) {
            w->deleteLater();
            QDBusPendingReply<QVariantMap> r = *w;
            auto it = m_players.find(service);
            if (r.isError() || it == m_players.end())
                return;
            const QVariantMap props = r.value();
            if (iface == kRootIface) {
                it->identity = props.value("Identity").toString();
                it->desktop = props.value("DesktopEntry").toString();
            } else {
                applyPlayerProps(*it, props);
                it->stampMs = nowMs();
            }
            if (it->identity.isEmpty())
                it->identity = service.mid(kPrefix.size()).section('.', 0, 0);
            choosePlayer();
            emit playersChanged();
            if (service == m_current)
                emit changed();
        });
    }
}

void Media::removePlayer(const QString &service)
{
    auto it = m_players.find(service);
    if (it == m_players.end())
        return;
    m_owners.remove(it->owner);
    m_players.erase(it);
    if (m_pinned == service)
        m_pinned.clear();
    choosePlayer();
    emit playersChanged();
}

void Media::applyPlayerProps(Player &p, const QVariantMap &props)
{
    for (auto it = props.cbegin(); it != props.cend(); ++it) {
        const QString &k = it.key();
        const QVariant v = unwrap(it.value());
        if (k == "PlaybackStatus") {
            p.status = v.toString();
            if (p.status == "Playing")
                p.lastActiveMs = nowMs();
        } else if (k == "Metadata") {
            p.meta = toMap(v);
        } else if (k == "Position") {
            p.positionUs = v.toLongLong();
            p.stampMs = nowMs();
        } else if (k == "Rate") {
            p.rate = v.toDouble() > 0 ? v.toDouble() : 1.0;
        } else if (k == "CanGoNext") {
            p.canNext = v.toBool();
        } else if (k == "CanGoPrevious") {
            p.canPrev = v.toBool();
        } else if (k == "CanSeek") {
            p.canSeek = v.toBool();
        } else if (k == "LoopStatus") {
            p.loop = v.toString();
        } else if (k == "Shuffle") {
            p.shuffle = v.toBool();
        }
    }
}

void Media::onPropertiesChanged(const QDBusMessage &msg)
{
    const QList<QVariant> args = msg.arguments();
    if (args.size() < 2 || args[0].toString() != kPlayerIface)
        return;
    const QString service = m_owners.value(msg.service());
    auto it = m_players.find(service);
    if (it == m_players.end())
        return;
    const QString prevStatus = it->status;
    const QVariantMap changedProps = toMap(args[1]);
    // A pause or seek without a Position means our interpolation is stale: freeze it now.
    if (changedProps.contains("PlaybackStatus") && !changedProps.contains("Position")) {
        if (prevStatus == "Playing")
            it->positionUs += qint64((nowMs() - it->stampMs) * 1000 * it->rate);
        it->stampMs = nowMs();
    }
    applyPlayerProps(*it, changedProps);
    if (changedProps.contains("Metadata") || changedProps.contains("PlaybackStatus"))
        refreshPosition(service);
    choosePlayer();
    if (service == m_current)
        emit changed();
    if (changedProps.contains("PlaybackStatus") || changedProps.contains("Metadata"))
        emit playersChanged();
}

void Media::onSeeked(const QDBusMessage &msg)
{
    const QString service = m_owners.value(msg.service());
    auto it = m_players.find(service);
    if (it == m_players.end() || msg.arguments().isEmpty())
        return;
    it->positionUs = msg.arguments().first().toLongLong();
    it->stampMs = nowMs();
    if (service == m_current)
        tick();
}

void Media::refreshPosition(const QString &service)
{
    auto msg = QDBusMessage::createMethodCall(service, kPath, kProps, "Get");
    msg << kPlayerIface << QStringLiteral("Position");
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg, 2000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, service](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        QDBusPendingReply<QDBusVariant> r = *w;
        auto it = m_players.find(service);
        if (r.isError() || it == m_players.end())
            return;
        it->positionUs = r.value().variant().toLongLong();
        it->stampMs = nowMs();
        if (service == m_current)
            tick();
    });
}

void Media::choosePlayer()
{
    QString best;
    if (!m_pinned.isEmpty() && m_players.contains(m_pinned))
        best = m_pinned;
    else {
        qint64 bestScore = -1;
        for (const Player &p : m_players) {
            if (ignored(p.service) || p.meta.isEmpty())
                continue;
            // Playing beats paused; among equals, the most recently active wins.
            const qint64 score = (p.status == "Playing" ? (1LL << 50) : 0) + p.lastActiveMs + (p.status == "Paused" ? 1 : 0);
            if (score > bestScore) {
                bestScore = score;
                best = p.service;
            }
        }
        // Keep the current player while it is still playing, to avoid flapping between two.
        if (!m_current.isEmpty() && m_players.contains(m_current) && m_players[m_current].status == "Playing" && !ignored(m_current))
            best = m_current;
    }
    if (best != m_current) {
        m_current = best;
        emit changed();
    }
    onTrackMaybeChanged();
    updateTick();
}

void Media::onTrackMaybeChanged()
{
    auto p = cur();
    const QString key = p ? (cleanArtist() + "\x1f" + cleanTitle()) : QString();
    const QString art = p ? p->meta.value("mpris:artUrl").toString() : QString();
    if (art != m_artSource) {
        m_artSource = art;
        loadArt(art);
    }
    if (key == m_trackKey)
        return;
    m_trackKey = key;
    m_lyricIndex = -1;
    if (p && playing())
        emit trackStarted(cleanTitle(), cleanArtist());
    fetchLyrics();
}

// ---------------------------------------------------------------- position

void Media::setTracking(bool t)
{
    if (t == m_tracking)
        return;
    m_tracking = t;
    updateTick();
    if (t && !m_current.isEmpty())
        refreshPosition(m_current);
    emit trackingChanged();
}

void Media::updateTick()
{
    const bool run = m_tracking && playing();
    if (run && !m_tick.isActive()) {
        m_tick.start();
        m_resync.start();
    } else if (!run && m_tick.isActive()) {
        m_tick.stop();
        m_resync.stop();
    }
    tick();
}

void Media::tick()
{
    auto p = cur();
    qint64 pos = 0;
    if (p) {
        pos = p->positionUs / 1000;
        if (p->status == "Playing")
            pos += qint64((nowMs() - p->stampMs) * p->rate);
        const qint64 len = length();
        if (len > 0)
            pos = qBound<qint64>(0, pos, len);
    }
    if (pos != m_position) {
        m_position = pos;
        emit positionChanged();
    }
    int idx = -1;
    for (int i = 0; i < m_lyrics.size(); ++i) {
        if (m_lyrics[i].toMap().value("time").toLongLong() <= pos + 150)
            idx = i;
        else
            break;
    }
    if (m_lyricsState != "synced")
        idx = -1;
    if (idx != m_lyricIndex) {
        m_lyricIndex = idx;
        emit lyricIndexChanged();
    }
}

QString Media::lyricLine() const
{
    return m_lyricIndex >= 0 && m_lyricIndex < m_lyrics.size() ? m_lyrics[m_lyricIndex].toMap().value("text").toString() : QString();
}

// ---------------------------------------------------------------- commands

void Media::call(const QString &method, const QVariantList &args)
{
    if (m_current.isEmpty())
        return;
    auto msg = QDBusMessage::createMethodCall(m_current, kPath, kPlayerIface, method);
    msg.setArguments(args);
    QDBusConnection::sessionBus().asyncCall(msg);
}

void Media::setPlayerProperty(const QString &name, const QVariant &value)
{
    if (m_current.isEmpty())
        return;
    auto msg = QDBusMessage::createMethodCall(m_current, kPath, kProps, "Set");
    msg << kPlayerIface << name << QVariant::fromValue(QDBusVariant(value));
    QDBusConnection::sessionBus().asyncCall(msg);
}

void Media::playPause() { call("PlayPause"); }
void Media::next() { call("Next"); }
void Media::previous() { call("Previous"); }

void Media::seek(qint64 ms)
{
    auto p = cur();
    if (!p || !p->canSeek)
        return;
    QVariant id = p->meta.value("mpris:trackid");
    QDBusObjectPath path = id.canConvert<QDBusObjectPath>() ? id.value<QDBusObjectPath>() : QDBusObjectPath(id.toString());
    if (path.path().isEmpty())
        path = QDBusObjectPath("/org/mpris/MediaPlayer2/TrackList/NoTrack");
    call("SetPosition", {QVariant::fromValue(path), qlonglong(ms * 1000)});
    auto it = m_players.find(m_current);
    it->positionUs = ms * 1000;
    it->stampMs = nowMs();
    tick();
}

void Media::cycleLoop()
{
    const QString l = loop();
    setPlayerProperty("LoopStatus", l == "None" ? "Playlist" : l == "Playlist" ? "Track" : "None");
}

void Media::toggleShuffle() { setPlayerProperty("Shuffle", !shuffle()); }

void Media::raise()
{
    if (m_current.isEmpty())
        return;
    QDBusConnection::sessionBus().asyncCall(QDBusMessage::createMethodCall(m_current, kPath, kRootIface, "Raise"));
}

void Media::selectPlayer(const QString &service)
{
    m_pinned = service;
    choosePlayer();
    emit changed();
}

// ---------------------------------------------------------------- album art

static QColor dominantColor(const QImage &src)
{
    const QImage img = src.scaled(24, 24, Qt::IgnoreAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_RGB32);
    double r = 0, g = 0, b = 0, wsum = 0;
    for (int y = 0; y < img.height(); ++y)
        for (int x = 0; x < img.width(); ++x) {
            const QColor c = QColor::fromRgb(img.pixel(x, y));
            // Weight vivid, mid-bright pixels: muddy greys and near-black backgrounds lose.
            const double w = 0.05 + c.hsvSaturationF() * c.valueF() * (1.0 - std::abs(c.valueF() - 0.6));
            r += c.redF() * w;
            g += c.greenF() * w;
            b += c.blueF() * w;
            wsum += w;
        }
    if (wsum <= 0)
        return QColor(120, 120, 140);
    QColor c = QColor::fromRgbF(r / wsum, g / wsum, b / wsum);
    float h, s, l;
    c.getHslF(&h, &s, &l);
    return QColor::fromHslF(h, std::min(1.0f, s * 1.25f), std::clamp(l, 0.35f, 0.62f));
}

void Media::setArt(const QString &localUrl)
{
    m_artUrl = localUrl;
    if (!localUrl.isEmpty()) {
        QImage img(QUrl(localUrl).toLocalFile());
        if (!img.isNull())
            m_artColor = dominantColor(img);
    }
    emit artChanged();
}

void Media::loadArt(const QString &url)
{
    if (url.isEmpty()) {
        setArt(QString());
        return;
    }
    const QUrl u(url);
    if (u.isLocalFile()) {
        setArt(url);
        return;
    }
    if (u.scheme() != "http" && u.scheme() != "https") {
        setArt(QString());
        return;
    }
    const QString dir = Config::cacheDir() + "/art";
    QDir().mkpath(dir);
    const QString file = dir + "/" + QCryptographicHash::hash(url.toUtf8(), QCryptographicHash::Sha1).toHex();
    if (QFileInfo::exists(file)) {
        setArt(QUrl::fromLocalFile(file).toString());
        return;
    }
    QNetworkRequest req(u);
    req.setHeader(QNetworkRequest::UserAgentHeader, "linPixel/1.0");
    req.setTransferTimeout(10000);
    QNetworkReply *reply = m_net->get(req);
    connect(reply, &QNetworkReply::finished, this, [this, reply, url, file] {
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError || url != m_artSource)
            return;
        QSaveFile f(file);
        if (f.open(QIODevice::WriteOnly)) {
            f.write(reply->readAll());
            f.commit();
            setArt(QUrl::fromLocalFile(file).toString());
        }
    });
}

// ---------------------------------------------------------------- lyrics

static QVariantList parseLrc(const QString &text)
{
    static const QRegularExpression tag(R"(\[(\d+):(\d+(?:[.:]\d+)?)\])");
    QList<QPair<qint64, QString>> lines;
    for (const QString &raw : text.split('\n')) {
        QList<qint64> times;
        auto it = tag.globalMatch(raw);
        qsizetype end = 0;
        while (it.hasNext()) {
            auto m = it.next();
            if (m.capturedStart() != end)
                break;
            const double secs = m.captured(1).toInt() * 60 + m.captured(2).replace(':', '.').toDouble();
            times << qint64(secs * 1000);
            end = m.capturedEnd();
        }
        const QString words = raw.mid(end).trimmed();
        for (qint64 t : times)
            lines.append({t, words});
    }
    std::stable_sort(lines.begin(), lines.end(), [](auto &a, auto &b) { return a.first < b.first; });
    QVariantList out;
    for (auto &l : lines)
        out << QVariantMap{{"time", l.first}, {"text", l.second}};
    return out;
}

void Media::setLyrics(const QString &synced, const QString &plain)
{
    if (!synced.trimmed().isEmpty()) {
        m_lyrics = parseLrc(synced);
        m_lyricsState = m_lyrics.isEmpty() ? "missing" : "synced";
    } else if (!plain.trimmed().isEmpty()) {
        m_lyrics.clear();
        for (const QString &l : plain.split('\n'))
            m_lyrics << QVariantMap{{"time", -1}, {"text", l.trimmed()}};
        m_lyricsState = "plain";
    } else {
        m_lyrics.clear();
        m_lyricsState = "missing";
    }
    m_lyricIndex = -1;
    emit lyricsChanged();
    tick();
}

void Media::retryLyrics()
{
    const QString file = Config::cacheDir() + "/lyrics/" + QCryptographicHash::hash(m_trackKey.toUtf8(), QCryptographicHash::Md5).toHex() + ".json";
    QFile::remove(file);
    fetchLyrics();
}

void Media::fetchLyrics()
{
    const quint64 request = ++m_lyricsRequest;
    m_lyrics.clear();
    m_lyricIndex = -1;
    const QString artist = cleanArtist(), title = cleanTitle();
    if (!Config::instance()->value("lyricsEnabled").toBool() || title.isEmpty() || !cur()) {
        m_lyricsState = "none";
        emit lyricsChanged();
        return;
    }
    const QString dir = Config::cacheDir() + "/lyrics";
    QDir().mkpath(dir);
    const QString file = dir + "/" + QCryptographicHash::hash(m_trackKey.toUtf8(), QCryptographicHash::Md5).toHex() + ".json";
    QFile cached(file);
    if (cached.open(QIODevice::ReadOnly)) {
        const QJsonObject o = QJsonDocument::fromJson(cached.readAll()).object();
        setLyrics(o.value("synced").toString(), o.value("plain").toString());
        return;
    }
    m_lyricsState = "loading";
    emit lyricsChanged();

    auto store = [this, file, request](const QString &synced, const QString &plain, bool cache) {
        if (request != m_lyricsRequest)
            return;
        if (cache) {
            QSaveFile f(file);
            if (f.open(QIODevice::WriteOnly)) {
                f.write(QJsonDocument(QJsonObject{{"synced", synced}, {"plain", plain}}).toJson(QJsonDocument::Compact));
                f.commit();
            }
        }
        setLyrics(synced, plain);
    };

    QUrl url("https://lrclib.net/api/search");
    QUrlQuery q;
    q.addQueryItem("track_name", title);
    if (!artist.isEmpty())
        q.addQueryItem("artist_name", artist);
    url.setQuery(q);
    QNetworkRequest req(url);
    req.setHeader(QNetworkRequest::UserAgentHeader, "linPixel/1.0");
    req.setTransferTimeout(12000);
    const qint64 lenSec = length() / 1000;
    QNetworkReply *reply = m_net->get(req);
    connect(reply, &QNetworkReply::finished, this, [reply, store, lenSec] {
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError) {
            store({}, {}, false); // offline: show "missing" but try again next time
            return;
        }
        const QJsonArray results = QJsonDocument::fromJson(reply->readAll()).array();
        // Prefer synced lyrics whose duration matches the track within a few seconds.
        QJsonObject best;
        int bestScore = -1;
        for (const QJsonValue &v : results) {
            const QJsonObject o = v.toObject();
            int score = 0;
            if (!o.value("syncedLyrics").toString().isEmpty())
                score += 4;
            if (!o.value("plainLyrics").toString().isEmpty())
                score += 1;
            if (lenSec > 0 && std::abs(o.value("duration").toDouble() - lenSec) <= 3)
                score += 3;
            if (score > bestScore) {
                bestScore = score;
                best = o;
            }
        }
        store(best.value("syncedLyrics").toString(), best.value("plainLyrics").toString(), true);
    });
}
