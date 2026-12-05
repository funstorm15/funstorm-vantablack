#pragma once
#include <QObject>
#include <QPointer>

#include <PulseAudioQt/Sink>
#include <PulseAudioQt/Source>
#include <QVariantList>

// Default output volume through PulseAudio/PipeWire. Emits `changedByUser` when the level
// changes from outside linPixel (keyboard keys, other mixers) so the notch can show it.
class Volume : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool available READ available NOTIFY changed)
    Q_PROPERTY(int level READ level NOTIFY changed)
    Q_PROPERTY(bool muted READ muted NOTIFY changed)
    Q_PROPERTY(QString device READ device NOTIFY changed)
    Q_PROPERTY(QString icon READ icon NOTIFY changed)
    Q_PROPERTY(bool micAvailable READ micAvailable NOTIFY micChanged)
    Q_PROPERTY(bool micMuted READ micMuted NOTIFY micChanged)
    Q_PROPERTY(QVariantList outputs READ outputs NOTIFY outputsChanged)

public:
    explicit Volume(QObject *parent = nullptr);

    bool available() const { return m_sink; }
    int level() const;
    bool muted() const;
    QString device() const;
    QString icon() const;

    Q_INVOKABLE void setLevel(int percent);
    Q_INVOKABLE void toggleMute();
    bool micAvailable() const { return m_source; }
    bool micMuted() const;
    QVariantList outputs() const;
    Q_INVOKABLE void toggleMic();
    Q_INVOKABLE void setOutput(const QString &name);

signals:
    void changed();
    void changedExternally();
    void micChanged();
    void outputsChanged();

private:
    void attachSink();
    void attachSource();
    QPointer<PulseAudioQt::Sink> m_sink;
    QPointer<PulseAudioQt::Source> m_source;
    qint64 m_lastOwnChange = 0;
    qint64 m_attachedAt = 0;
};
