#pragma once
#include <QObject>
#include <QTimer>
#include <QVariantList>

// CPU, memory, network, battery and temperature from /proc and /sys.
// Samples every 5 s normally, every second while `fast` (panel open).
class SystemStats : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool fast READ fast WRITE setFast NOTIFY fastChanged)
    Q_PROPERTY(int cpu READ cpu NOTIFY updated)
    Q_PROPERTY(int memPercent READ memPercent NOTIFY updated)
    Q_PROPERTY(QString memText READ memText NOTIFY updated)
    Q_PROPERTY(QString netDown READ netDown NOTIFY updated)
    Q_PROPERTY(QString netUp READ netUp NOTIFY updated)
    Q_PROPERTY(int battery READ battery NOTIFY updated)
    Q_PROPERTY(bool charging READ charging NOTIFY updated)
    Q_PROPERTY(int temp READ temp NOTIFY updated)
    Q_PROPERTY(int gpu READ gpu NOTIFY updated)
    Q_PROPERTY(int gpuTemp READ gpuTemp NOTIFY updated)
    Q_PROPERTY(QVariantList cpuHistory READ cpuHistory NOTIFY updated)
    Q_PROPERTY(QString uptime READ uptime NOTIFY updated)
    // Critical states, with hysteresis so they do not flicker: CPU 85%+ held for 10 s (cleared
    // below 75%), memory 90%+ (cleared below 86%), battery 15% or less while not charging.
    Q_PROPERTY(bool cpuCritical READ cpuCritical NOTIFY criticalChanged)
    Q_PROPERTY(bool memCritical READ memCritical NOTIFY criticalChanged)
    Q_PROPERTY(bool batteryCritical READ batteryCritical NOTIFY criticalChanged)
    Q_PROPERTY(bool anyCritical READ anyCritical NOTIFY criticalChanged)

public:
    explicit SystemStats(QObject *parent = nullptr);

    bool fast() const { return m_fast; }
    void setFast(bool f);
    int cpu() const { return m_cpu; }
    int memPercent() const { return m_memPercent; }
    QString memText() const { return m_memText; }
    QString netDown() const { return m_netDown; }
    QString netUp() const { return m_netUp; }
    int battery() const { return m_battery; }
    bool charging() const { return m_charging; }
    int temp() const { return m_temp; }
    int gpu() const { return m_gpu; }
    int gpuTemp() const { return m_gpuTemp; }
    QVariantList cpuHistory() const { return m_history; }
    QString uptime() const { return m_uptime; }
    bool cpuCritical() const { return m_cpuCrit; }
    bool memCritical() const { return m_memCrit; }
    bool batteryCritical() const { return m_batCrit; }
    bool anyCritical() const { return m_cpuCrit || m_memCrit || m_batCrit; }

signals:
    void fastChanged();
    void updated();
    void criticalChanged();
    void criticalStarted(const QString &kind); // "cpu" | "memory" | "battery"

private:
    void sample();
    void sampleNvidia();
    void findSensors();
    void updateCritical();

    QTimer m_timer;
    bool m_fast = false;
    int m_cpu = 0, m_memPercent = 0, m_battery = -1, m_temp = -1, m_gpu = -1, m_gpuTemp = -1;
    bool m_charging = false;
    bool m_hasNvidia = false, m_nvidiaBusy = false;
    qint64 m_lastNvidiaMs = 0;
    QString m_memText = "--", m_netDown = "--", m_netUp = "--", m_uptime;
    QVariantList m_history;
    quint64 m_prevIdle = 0, m_prevTotal = 0, m_prevRx = 0, m_prevTx = 0;
    qint64 m_prevNetMs = 0;
    QString m_batteryDir, m_tempFile, m_gpuFile;
    bool m_cpuCrit = false, m_memCrit = false, m_batCrit = false;
    qint64 m_cpuHighSince = 0;
};
