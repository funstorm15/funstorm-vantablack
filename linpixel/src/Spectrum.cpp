#include "Spectrum.h"
#include <QDir>
#include <QFile>
#include <QStandardPaths>

Spectrum::Spectrum(QObject *parent) : QObject(parent)
{
    m_cava = QStandardPaths::findExecutable(QStringLiteral("cava"));
    for (int i = 0; i < kBars; ++i) m_bars << 0.0;
    QString dir = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    if (dir.isEmpty()) dir = QDir::tempPath();
    m_config = dir + QStringLiteral("/linpixel-cava.conf");
}

Spectrum::~Spectrum() { stop(); }

void Spectrum::setActive(bool on)
{
    if (m_active == on) return;
    m_active = on;
    emit activeChanged();
    if (on) start(); else stop();
}

void Spectrum::start()
{
    if (m_cava.isEmpty() || m_proc) return;
    QFile f(m_config);
    if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        f.write(QStringLiteral(
            "[general]\nbars = %1\nframerate = 60\nautosens = 1\nlower_cutoff_freq = 40\nhigher_cutoff_freq = 12000\n"
            "[input]\nmethod = pipewire\nsource = auto\n"
            "[output]\nmethod = raw\nraw_target = /dev/stdout\ndata_format = ascii\nascii_max_range = 1000\n"
            "bar_delimiter = 59\nframe_delimiter = 10\nchannels = mono\nmono_option = average\n"
            "[smoothing]\nnoise_reduction = 55\n").arg(kBars).toUtf8());
        f.close();
    }
    m_proc = new QProcess(this);
    m_proc->setProcessChannelMode(QProcess::SeparateChannels);
    m_proc->setStandardErrorFile(QProcess::nullDevice());
    connect(m_proc, &QProcess::readyReadStandardOutput, this, &Spectrum::onOutput);
    connect(m_proc, &QProcess::finished, this, [this] {
        if (!m_proc) return;
        m_proc->deleteLater();
        m_proc = nullptr;
        setLive(false);
    });
    m_proc->start(m_cava, {QStringLiteral("-p"), m_config});
}

void Spectrum::stop()
{
    if (m_proc) {
        QProcess *p = m_proc;
        m_proc = nullptr;
        p->disconnect(this);
        p->terminate();
        if (!p->waitForFinished(300)) p->kill();
        p->deleteLater();
    }
    m_buf.clear();
    setLive(false);
    for (auto &v : m_bars) v = 0.0;
    m_level = m_bass = 0;
    emit barsChanged();
}

void Spectrum::setLive(bool on)
{
    if (m_live == on) return;
    m_live = on;
    emit liveChanged();
}

void Spectrum::onOutput()
{
    m_buf += m_proc->readAllStandardOutput();
    // Only the newest complete frame matters.
    const int end = m_buf.lastIndexOf('\n');
    if (end < 0) return;
    const int start = m_buf.lastIndexOf('\n', end - 1) + 1;
    const QList<QByteArray> parts = m_buf.mid(start, end - start).split(';');
    m_buf.remove(0, end + 1);
    QVariantList bars;
    bars.reserve(kBars);
    qreal sum = 0, low = 0;
    for (int i = 0; i < kBars; ++i) {
        const qreal v = i < parts.size() ? qBound(0.0, parts[i].trimmed().toDouble() / 1000.0, 1.0) : 0.0;
        bars << v;
        sum += v;
        if (i < kBars / 6) low += v;
    }
    m_bars = bars;
    m_level = sum / kBars;
    m_bass = low / (kBars / 6);
    setLive(true);
    emit barsChanged();
}
