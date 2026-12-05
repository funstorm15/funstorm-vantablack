#pragma once
#include <QObject>
#include <QTimer>
#include <QVariantList>

class QNetworkAccessManager;

// Forecast from Open-Meteo (no account, no key). The place is chosen in Settings
// through Open-Meteo's geocoding search; nothing is sent until one is chosen.
class Weather : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString state READ state NOTIFY changed)       // none | loading | ok | error
    Q_PROPERTY(int temperature READ temperature NOTIFY changed)
    Q_PROPERTY(int feelsLike READ feelsLike NOTIFY changed)
    Q_PROPERTY(QString description READ description NOTIFY changed)
    Q_PROPERTY(QString icon READ icon NOTIFY changed)
    Q_PROPERTY(QString wind READ wind NOTIFY changed)
    Q_PROPERTY(QString city READ city NOTIFY changed)
    Q_PROPERTY(QVariantList days READ days NOTIFY changed)
    Q_PROPERTY(QVariantList searchResults READ searchResults NOTIFY searchResultsChanged)

public:
    explicit Weather(QObject *parent = nullptr);

    QString state() const { return m_state; }
    int temperature() const { return m_temp; }
    int feelsLike() const { return m_feels; }
    QString description() const { return m_desc; }
    QString icon() const { return m_icon; }
    QString wind() const { return m_wind; }
    QString city() const;
    QVariantList days() const { return m_days; }
    QVariantList searchResults() const { return m_results; }

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void searchPlace(const QString &query);
    Q_INVOKABLE void choosePlace(const QVariantMap &place);

signals:
    void changed();
    void searchResultsChanged();

private:
    static QString describe(int code);
    static QString iconFor(int code, bool day);

    QNetworkAccessManager *m_net;
    QTimer m_timer;
    QString m_state = "none", m_desc, m_icon = "weather-none-available", m_wind;
    int m_temp = 0, m_feels = 0;
    QVariantList m_days, m_results;
};
