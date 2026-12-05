#pragma once
#include <QColor>
#include <QDBusMessage>
#include <QHash>
#include <QObject>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>

class QNetworkAccessManager;

// Now playing over MPRIS (any player on the session bus), album-art color and
// synced lyrics from LRCLIB. Position is interpolated locally and only ticks while
// someone is watching (`tracking`), so a collapsed notch costs nothing.
class Media : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool hasPlayer READ hasPlayer NOTIFY changed)
    Q_PROPERTY(bool playing READ playing NOTIFY changed)
    Q_PROPERTY(QString title READ title NOTIFY changed)
    Q_PROPERTY(QString artist READ artist NOTIFY changed)
    Q_PROPERTY(QString album READ album NOTIFY changed)
    Q_PROPERTY(QString artUrl READ artUrl NOTIFY artChanged)
    Q_PROPERTY(QColor artColor READ artColor NOTIFY artChanged)
    Q_PROPERTY(qint64 length READ length NOTIFY changed)
    Q_PROPERTY(qint64 position READ position NOTIFY positionChanged)
    Q_PROPERTY(QString playerName READ playerName NOTIFY changed)
    Q_PROPERTY(QString playerIcon READ playerIcon NOTIFY changed)
    Q_PROPERTY(bool canNext READ canNext NOTIFY changed)
    Q_PROPERTY(bool canPrevious READ canPrevious NOTIFY changed)
    Q_PROPERTY(bool canSeek READ canSeek NOTIFY changed)
    Q_PROPERTY(QString loop READ loop NOTIFY changed)
    Q_PROPERTY(bool shuffle READ shuffle NOTIFY changed)
    Q_PROPERTY(QVariantList players READ players NOTIFY playersChanged)
    Q_PROPERTY(QString currentService READ currentService NOTIFY changed)
    Q_PROPERTY(bool tracking READ tracking WRITE setTracking NOTIFY trackingChanged)
    Q_PROPERTY(QVariantList lyrics READ lyrics NOTIFY lyricsChanged)
    Q_PROPERTY(QString lyricsState READ lyricsState NOTIFY lyricsChanged)
    Q_PROPERTY(int lyricIndex READ lyricIndex NOTIFY lyricIndexChanged)
    Q_PROPERTY(QString lyricLine READ lyricLine NOTIFY lyricIndexChanged)

public:
    explicit Media(QObject *parent = nullptr);

    bool hasPlayer() const { return !m_current.isEmpty(); }
    bool playing() const;
    QString title() const;
    QString artist() const;
    QString album() const;
    QString artUrl() const { return m_artUrl; }
    QColor artColor() const { return m_artColor; }
    qint64 length() const;
    qint64 position() const { return m_position; }
    QString playerName() const;
    QString playerIcon() const;
    bool canNext() const;
    bool canPrevious() const;
    bool canSeek() const;
    QString loop() const;
    bool shuffle() const;
    QVariantList players() const;
    QString currentService() const { return m_current; }
    bool tracking() const { return m_tracking; }
    void setTracking(bool t);
    QVariantList lyrics() const { return m_lyrics; }
    QString lyricsState() const { return m_lyricsState; }
    int lyricIndex() const { return m_lyricIndex; }
    QString lyricLine() const;

    Q_INVOKABLE void playPause();
    Q_INVOKABLE void next();
    Q_INVOKABLE void previous();
    Q_INVOKABLE void seek(qint64 ms);
    Q_INVOKABLE void cycleLoop();
    Q_INVOKABLE void toggleShuffle();
    Q_INVOKABLE void raise();
    Q_INVOKABLE void selectPlayer(const QString &service);
    Q_INVOKABLE void retryLyrics();

signals:
    void changed();
    void artChanged();
    void positionChanged();
    void playersChanged();
    void trackingChanged();
    void lyricsChanged();
    void lyricIndexChanged();
    void trackStarted(const QString &title, const QString &artist);

private slots:
    void onNameOwnerChanged(const QString &name, const QString &oldOwner, const QString &newOwner);
    void onPropertiesChanged(const QDBusMessage &msg);
    void onSeeked(const QDBusMessage &msg);

private:
    struct Player {
        QString service, owner, identity, desktop, status, loop = "None";
        QVariantMap meta;
        qint64 positionUs = 0, stampMs = 0, lastActiveMs = 0;
        double rate = 1.0;
        bool canNext = false, canPrev = false, canSeek = false, shuffle = false;
    };

    void addPlayer(const QString &service);
    void removePlayer(const QString &service);
    void applyPlayerProps(Player &p, const QVariantMap &props);
    void refreshPosition(const QString &service);
    void choosePlayer();
    void call(const QString &method, const QVariantList &args = {});
    void setPlayerProperty(const QString &name, const QVariant &value);
    void updateTick();
    void tick();
    void onTrackMaybeChanged();
    void loadArt(const QString &url);
    void setArt(const QString &localUrl);
    void fetchLyrics();
    void setLyrics(const QString &synced, const QString &plain);
    bool ignored(const QString &service) const;
    const Player *cur() const;
    QString cleanArtist() const;
    QString cleanTitle() const;

    QHash<QString, Player> m_players;
    QHash<QString, QString> m_owners; // unique name -> service
    QString m_current, m_pinned;
    QString m_trackKey, m_artSource, m_artUrl;
    QColor m_artColor = QColor(120, 120, 140);
    qint64 m_position = 0;
    bool m_tracking = false;
    QTimer m_tick, m_resync;
    QNetworkAccessManager *m_net;
    QVariantList m_lyrics;
    QString m_lyricsState = "none";
    int m_lyricIndex = -1;
    quint64 m_lyricsRequest = 0;
};
