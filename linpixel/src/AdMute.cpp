#include "AdMute.h"
#include "Config.h"

#include <PulseAudioQt/Client>
#include <PulseAudioQt/Context>
#include <PulseAudioQt/SinkInput>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QDBusVariant>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QAudioOutput>
#include <QMediaPlayer>
#include <QUrl>
#include <QVariantAnimation>

// Overridable for testing with a fake player and stream, without touching the real Spotify.
static const QString kService = qEnvironmentVariable("LINPIXEL_ADMUTE_SERVICE", QStringLiteral("org.mpris.MediaPlayer2.spotify"));
static const QString kStreamMatch = qEnvironmentVariable("LINPIXEL_ADMUTE_STREAM", QStringLiteral("spotify"));
static const QString kPath = QStringLiteral("/org/mpris/MediaPlayer2");
static const QString kPlayerIface = QStringLiteral("org.mpris.MediaPlayer2.Player");
static const QString kProps = QStringLiteral("org.freedesktop.DBus.Properties");

static QVariant unwrapVariant(const QVariant &v)
{
    return v.canConvert<QDBusVariant>() ? v.value<QDBusVariant>().variant() : v;
}

static QVariantMap toMap(const QVariant &v)
{
    const QVariant u = unwrapVariant(v);
    if (u.canConvert<QDBusArgument>())
        return qdbus_cast<QVariantMap>(u.value<QDBusArgument>());
    return u.toMap();
}

static bool enabled() { return Config::instance()->value("adMute").toBool(); }

AdMute::AdMute(QObject *parent)
    : QObject(parent)
{
    m_recover = QFile::exists(markerPath());
    m_recoverTimer.setSingleShot(true);
    m_recoverTimer.setInterval(15000);
    connect(&m_recoverTimer, &QTimer::timeout, this, [this] {
        m_recover = false;
        if (!m_inAd)
            QFile::remove(markerPath());
    });
    if (m_recover)
        m_recoverTimer.start();

    // A short grace period after the ad ends, so its last syllable is not heard.
    m_endDelay.setSingleShot(true);
    m_endDelay.setInterval(250);
    connect(&m_endDelay, &QTimer::timeout, this, &AdMute::update);

    m_previewTimer.setSingleShot(true);
    m_previewTimer.setInterval(9000);
    connect(&m_previewTimer, &QTimer::timeout, this, [this] { m_previewing = false; update(); });

    auto bus = QDBusConnection::sessionBus();
    bus.connect(kService, kPath, kProps, "PropertiesChanged", this, SLOT(onPropertiesChanged(QDBusMessage)));
    auto *watcher = new QDBusServiceWatcher(kService, bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watcher, &QDBusServiceWatcher::serviceRegistered, this, &AdMute::fetchState);
    connect(watcher, &QDBusServiceWatcher::serviceUnregistered, this, [this] {
        m_playing = false;
        setInAd(false);
    });

    if (auto *ctx = PulseAudioQt::Context::instance()) {
        connect(ctx, &PulseAudioQt::Context::sinkInputAdded, this, [this](PulseAudioQt::SinkInput *s) {
            // Properties can arrive a moment after the stream itself.
            auto check = [this, s = QPointer<PulseAudioQt::SinkInput>(s)] {
                if (!s || !isSpotifyStream(s))
                    return;
                if (m_inAd && enabled())
                    muteStream(s);
                else if (m_recover && s->isMuted())
                    s->setMuted(false);
            };
            check();
            connect(s, &PulseAudioQt::PulseObject::propertiesChanged, this, check);
        });
    }

    connect(Config::instance(), &Config::settingChanged, this, [this](const QString &k) {
        if (k.startsWith("ad")) {
            if (k == "adSoundFile" && m_player) {
                m_player->stop();
                m_player->setSource({});
            }
            update();
        }
    });
    fetchState();
}

AdMute::~AdMute()
{
    // setMuted() is asynchronous and the process is about to exit, so the request could be lost
    // and Spotify left muted. Unmute synchronously, and keep the marker unless that worked, so the
    // next start can still recover.
    bool ok = true;
    for (const auto &s : std::as_const(m_mutedByUs))
        if (s)
            ok &= QProcess::execute("pactl", {"set-sink-input-mute", QString::number(s->index()), "0"}) == 0;
    m_mutedByUs.clear();
    if (ok)
        QFile::remove(markerPath());
}

QString AdMute::markerPath() const { return Config::cacheDir() + "/spotify-ad-muted"; }

void AdMute::fetchState()
{
    auto msg = QDBusMessage::createMethodCall(kService, kPath, kProps, "GetAll");
    msg << kPlayerIface;
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg, 3000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        QDBusPendingReply<QVariantMap> r = *w;
        if (!r.isError())
            apply(r.value());
        else if (m_recover)
            unmuteAll(); // Spotify is not running: nothing to recover yet
    });
}

void AdMute::onPropertiesChanged(const QDBusMessage &msg)
{
    const QList<QVariant> args = msg.arguments();
    if (args.size() >= 2 && args[0].toString() == kPlayerIface)
        apply(toMap(args[1]));
}

void AdMute::apply(const QVariantMap &props)
{
    if (props.contains("PlaybackStatus"))
        m_playing = unwrapVariant(props.value("PlaybackStatus")).toString() == "Playing";
    if (props.contains("Metadata"))
        setInAd(looksLikeAd(toMap(props.value("Metadata"))));
    else
        update();
}

bool AdMute::looksLikeAd(const QVariantMap &meta)
{
    const QVariant idv = unwrapVariant(meta.value("mpris:trackid"));
    const QString id = idv.canConvert<QDBusObjectPath>() ? idv.value<QDBusObjectPath>().path() : idv.toString();
    const QString url = unwrapVariant(meta.value("xesam:url")).toString();
    const QString title = unwrapVariant(meta.value("xesam:title")).toString();
    const QStringList artists = unwrapVariant(meta.value("xesam:artist")).toStringList();
    if (id.startsWith("/com/spotify/ad/") || id.startsWith("spotify:ad:") || url.contains("open.spotify.com/ad/"))
        return true;
    if (title.compare("Advertisement", Qt::CaseInsensitive) == 0)
        return true;
    // Some ads come through as just "Spotify" with no artist and no track/episode id.
    const bool realItem = id.contains("/track/") || id.contains("/episode/") || id.contains(":track:") || id.contains(":episode:");
    return !realItem && title == "Spotify" && artists.join("").trimmed().isEmpty();
}

void AdMute::setInAd(bool ad)
{
    if (ad == m_inAd) {
        update();
        return;
    }
    m_inAd = ad;
    emit activeChanged();
    if (ad) {
        m_endDelay.stop();
        update();
        if (enabled())
            emit adStarted();
    } else {
        m_endDelay.start();
    }
}

void AdMute::update()
{
    const bool muting = m_inAd && enabled();
    auto *ctx = PulseAudioQt::Context::instance();
    if (muting) {
        if (ctx)
            for (auto *s : ctx->sinkInputs())
                if (isSpotifyStream(s))
                    muteStream(s);
    } else if (!m_endDelay.isActive()) {
        unmuteAll();
    }

    const bool soundOn = (muting && m_playing && Config::instance()->value("adSound").toBool()) || m_previewing;
    if (soundOn)
        startSound();
    else if (!m_endDelay.isActive())
        stopSound();
}

bool AdMute::isSpotifyStream(PulseAudioQt::SinkInput *s) const
{
    if (!s)
        return false;
    const QVariantMap p = s->properties();
    const QString app = p.value("application.name").toString();
    const QString bin = p.value("application.process.binary").toString();
    const QString id = p.value("application.id").toString();
    return app.contains(kStreamMatch, Qt::CaseInsensitive) || bin.contains(kStreamMatch, Qt::CaseInsensitive)
        || id.contains(kStreamMatch, Qt::CaseInsensitive);
}

void AdMute::muteStream(PulseAudioQt::SinkInput *s)
{
    for (const auto &p : std::as_const(m_mutedByUs))
        if (p == s)
            return;
    if (s->isMuted()) {
        // Muted already: by the person (leave it to them), or by a linPixel that quit during an
        // ad (the marker says so), in which case it is ours to unmute when the ad ends.
        if (m_recover)
            m_mutedByUs.append(s);
        return;
    }
    s->setMuted(true);
    m_mutedByUs.append(s);
    QFile f(markerPath());
    if (f.open(QIODevice::WriteOnly))
        f.write("1");
}

void AdMute::unmuteAll()
{
    for (const auto &s : std::as_const(m_mutedByUs))
        if (s)
            s->setMuted(false);
    if (m_recover) {
        // linPixel quit during an ad last time: undo that mute once.
        if (auto *ctx = PulseAudioQt::Context::instance())
            for (auto *s : ctx->sinkInputs())
                if (isSpotifyStream(s) && s->isMuted())
                    s->setMuted(false);
    }
    const bool hadAny = !m_mutedByUs.isEmpty();
    m_mutedByUs.clear();
    if (hadAny || (m_recover && !m_recoverTimer.isActive()))
        QFile::remove(markerPath());
}

void AdMute::startSound()
{
    if (!m_player) {
        // A media player rather than a sound effect: sound effects play as "event" sounds, and
        // event sounds are often muted (they are here), which silenced the tune. This plays as "music".
        m_player = new QMediaPlayer(this);
        m_output = new QAudioOutput(this);
        m_output->setVolume(0);
        m_player->setAudioOutput(m_output);
        m_player->setLoops(QMediaPlayer::Infinite);
        m_fade = new QVariantAnimation(this);
        m_fade->setEasingCurve(QEasingCurve::InOutSine);
        connect(m_fade, &QVariantAnimation::valueChanged, this, [this](const QVariant &v) { m_output->setVolume(v.toFloat()); });
    }
    if (m_player->source().isEmpty()) {
        const QString custom = Config::instance()->value("adSoundFile").toString();
        m_player->setSource(!custom.isEmpty() && QFileInfo(custom).isFile() ? QUrl::fromLocalFile(custom)
                                                                            : QUrl("qrc:/assets/sounds/ad-break.wav"));
    }
    const double target = qBound(0.05, Config::instance()->value("adSoundVolume").toDouble(), 1.0);
    const bool playing = m_player->playbackState() == QMediaPlayer::PlayingState;
    if (playing && m_fade->endValue().toDouble() == target)
        return;
    fadeTo(target, 1800, false);
    if (!playing)
        m_player->play();
}

void AdMute::stopSound()
{
    if (m_player && m_player->playbackState() == QMediaPlayer::PlayingState && m_fade->endValue().toDouble() != 0)
        fadeTo(0, 900, true);
}

void AdMute::fadeTo(double volume, int ms, bool stopAfter)
{
    m_fade->stop();
    disconnect(m_fade, &QVariantAnimation::finished, this, nullptr);
    m_fade->setStartValue(double(m_output->volume()));
    m_fade->setEndValue(volume);
    m_fade->setDuration(ms);
    if (stopAfter)
        connect(m_fade, &QVariantAnimation::finished, this, [this] { m_player->stop(); });
    m_fade->start();
}

void AdMute::preview()
{
    m_previewing = true;
    m_previewTimer.start();
    update();
}
