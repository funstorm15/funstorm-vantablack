#include "Volume.h"

#include <PulseAudioQt/Context>
#include <PulseAudioQt/Server>
#include <PulseAudioQt/Sink>
#include <QDateTime>

static qint64 nowMs() { return QDateTime::currentMSecsSinceEpoch(); }

Volume::Volume(QObject *parent)
    : QObject(parent)
{
    PulseAudioQt::Context::setApplicationId("io.linpixel");
    auto *ctx = PulseAudioQt::Context::instance();
    if (ctx && ctx->server()) {
        connect(ctx->server(), &PulseAudioQt::Server::defaultSinkChanged, this, &Volume::attachSink);
        connect(ctx->server(), &PulseAudioQt::Server::defaultSourceChanged, this, &Volume::attachSource);
    }
    if (ctx) {
        connect(ctx, &PulseAudioQt::Context::sinkAdded, this, &Volume::outputsChanged);
        connect(ctx, &PulseAudioQt::Context::sinkRemoved, this, &Volume::outputsChanged);
    }
    attachSink();
    attachSource();
}

void Volume::attachSink()
{
    if (m_sink)
        disconnect(m_sink, nullptr, this, nullptr);
    auto *ctx = PulseAudioQt::Context::instance();
    m_sink = ctx && ctx->server() ? ctx->server()->defaultSink() : nullptr;
    m_attachedAt = nowMs();
    if (m_sink) {
        auto onChange = [this] {
            emit changed();
            // Ignore our own slider and the burst of updates right after attaching.
            if (nowMs() - m_lastOwnChange > 600 && nowMs() - m_attachedAt > 1500)
                emit changedExternally();
        };
        connect(m_sink, &PulseAudioQt::Sink::volumeChanged, this, onChange);
        connect(m_sink, &PulseAudioQt::Sink::mutedChanged, this, onChange);
        connect(m_sink, &PulseAudioQt::Sink::descriptionChanged, this, &Volume::changed);
    }
    emit changed();
    emit outputsChanged();
}

int Volume::level() const
{
    return m_sink ? qRound(100.0 * double(m_sink->volume()) / double(PulseAudioQt::normalVolume())) : 0;
}

bool Volume::muted() const { return m_sink && m_sink->isMuted(); }
QString Volume::device() const { return m_sink ? m_sink->description() : QString(); }

QString Volume::icon() const
{
    if (!m_sink || muted() || level() == 0)
        return "audio-volume-muted";
    return level() < 34 ? "audio-volume-low" : level() < 67 ? "audio-volume-medium" : "audio-volume-high";
}

void Volume::setLevel(int percent)
{
    if (!m_sink)
        return;
    m_lastOwnChange = nowMs();
    m_sink->setVolume(qint64(double(std::clamp(percent, 0, 150)) / 100.0 * double(PulseAudioQt::normalVolume())));
    if (m_sink->isMuted() && percent > 0)
        m_sink->setMuted(false);
}

void Volume::toggleMute()
{
    if (!m_sink)
        return;
    m_lastOwnChange = nowMs();
    m_sink->setMuted(!m_sink->isMuted());
}

void Volume::attachSource()
{
    if (m_source)
        disconnect(m_source, nullptr, this, nullptr);
    auto *ctx = PulseAudioQt::Context::instance();
    m_source = ctx && ctx->server() ? ctx->server()->defaultSource() : nullptr;
    if (m_source)
        connect(m_source, &PulseAudioQt::Source::mutedChanged, this, &Volume::micChanged);
    emit micChanged();
}

bool Volume::micMuted() const { return m_source && m_source->isMuted(); }

void Volume::toggleMic()
{
    if (m_source)
        m_source->setMuted(!m_source->isMuted());
}

QVariantList Volume::outputs() const
{
    QVariantList out;
    auto *ctx = PulseAudioQt::Context::instance();
    if (!ctx)
        return out;
    for (PulseAudioQt::Sink *s : ctx->sinks()) {
        if (s->isVirtualDevice())
            continue;
        out << QVariantMap{{"name", s->name()}, {"label", s->description()}, {"default", m_sink && s == m_sink.data()}};
    }
    return out;
}

void Volume::setOutput(const QString &name)
{
    auto *ctx = PulseAudioQt::Context::instance();
    if (!ctx)
        return;
    for (PulseAudioQt::Sink *s : ctx->sinks())
        if (s->name() == name)
            s->setDefault(true);
}
