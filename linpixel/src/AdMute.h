#pragma once
#include <QDBusMessage>
#include <QList>
#include <QObject>
#include <QPointer>
#include <QTimer>
#include <QVariantMap>

class QAudioOutput;
class QMediaPlayer;
class QVariantAnimation;
namespace PulseAudioQt { class SinkInput; }

// Spotify ad breaks: while Spotify's MPRIS metadata says an ad is playing, only Spotify's
// own audio stream is muted and a soft waiting tune plays instead (faded in and out).
// Everything is undone when the next real track starts. A marker file in the cache dir
// lets a crashed linPixel unmute Spotify again on its next start.
class AdMute : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool active READ active NOTIFY activeChanged)

public:
    explicit AdMute(QObject *parent = nullptr);
    ~AdMute() override;

    bool active() const { return m_inAd; }
    Q_INVOKABLE void preview();

signals:
    void activeChanged();
    void adStarted();

private slots:
    void onPropertiesChanged(const QDBusMessage &msg);

private:
    void fetchState();
    void apply(const QVariantMap &props);
    void setInAd(bool ad);
    void update();
    void muteStream(PulseAudioQt::SinkInput *s);
    void unmuteAll();
    void startSound();
    void stopSound();
    void fadeTo(double volume, int ms, bool stopAfter);
    bool isSpotifyStream(PulseAudioQt::SinkInput *s) const;
    static bool looksLikeAd(const QVariantMap &meta);
    QString markerPath() const;

    bool m_inAd = false;
    bool m_playing = false;
    bool m_recover = false;
    bool m_previewing = false;
    QList<QPointer<PulseAudioQt::SinkInput>> m_mutedByUs;
    QMediaPlayer *m_player = nullptr;
    QAudioOutput *m_output = nullptr;
    QVariantAnimation *m_fade = nullptr;
    QTimer m_endDelay, m_previewTimer, m_recoverTimer;
};
