#pragma once
#include <QObject>
#include <QProcess>
#include <QVariantList>

// Live audio spectrum for the equalizers, read from cava (raw ASCII output) on the PipeWire
// monitor of the default output. cava only runs while `active` is true (something on screen
// shows an equalizer and music is playing), so it costs nothing the rest of the time.
class Spectrum : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool available READ available CONSTANT)
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)
    Q_PROPERTY(bool live READ live NOTIFY liveChanged)          // data is arriving
    Q_PROPERTY(QVariantList bars READ bars NOTIFY barsChanged)  // 0..1 each, low to high
    Q_PROPERTY(qreal level READ level NOTIFY barsChanged)       // overall loudness, 0..1
    Q_PROPERTY(qreal bass READ bass NOTIFY barsChanged)         // low end, 0..1
public:
    explicit Spectrum(QObject *parent = nullptr);
    ~Spectrum() override;
    static constexpr int kBars = 32;
    bool available() const { return !m_cava.isEmpty(); }
    bool active() const { return m_active; }
    void setActive(bool on);
    bool live() const { return m_live; }
    QVariantList bars() const { return m_bars; }
    qreal level() const { return m_level; }
    qreal bass() const { return m_bass; }
signals:
    void activeChanged();
    void liveChanged();
    void barsChanged();
private:
    void start();
    void stop();
    void onOutput();
    void setLive(bool on);
    QString m_cava;
    QString m_config;
    QProcess *m_proc = nullptr;
    QByteArray m_buf;
    bool m_active = false;
    bool m_live = false;
    QVariantList m_bars;
    qreal m_level = 0;
    qreal m_bass = 0;
};
