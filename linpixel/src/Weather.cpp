#include "Weather.h"
#include "Config.h"

#include <QDate>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QUrlQuery>

Weather::Weather(QObject *parent)
    : QObject(parent)
    , m_net(new QNetworkAccessManager(this))
{
    m_timer.setTimerType(Qt::VeryCoarseTimer);
    m_timer.setInterval(30 * 60 * 1000);
    connect(&m_timer, &QTimer::timeout, this, &Weather::refresh);
    m_timer.start();
    connect(Config::instance(), &Config::settingChanged, this, [this](const QString &k) {
        if (k == "weatherUnit")
            refresh();
    });
    QTimer::singleShot(1500, this, &Weather::refresh);
}

QString Weather::city() const { return Config::instance()->value("weatherCity").toString(); }

QString Weather::describe(int c)
{
    if (c == 0) return "Clear";
    if (c == 1) return "Mostly clear";
    if (c == 2) return "Partly cloudy";
    if (c == 3) return "Overcast";
    if (c == 45 || c == 48) return "Fog";
    if (c >= 51 && c <= 57) return "Drizzle";
    if (c >= 61 && c <= 67) return c >= 66 ? "Freezing rain" : "Rain";
    if (c >= 71 && c <= 77) return "Snow";
    if (c >= 80 && c <= 82) return "Showers";
    if (c == 85 || c == 86) return "Snow showers";
    if (c >= 95) return "Thunderstorm";
    return "Unknown";
}

// Breeze weather icons (present in every Plasma install).
QString Weather::iconFor(int c, bool day)
{
    if (c == 0) return day ? "weather-clear" : "weather-clear-night";
    if (c == 1 || c == 2) return day ? "weather-few-clouds" : "weather-few-clouds-night";
    if (c == 3) return "weather-overcast";
    if (c == 45 || c == 48) return "weather-fog";
    if (c >= 51 && c <= 57) return "weather-showers-scattered";
    if (c == 66 || c == 67) return "weather-freezing-rain";
    if (c >= 61 && c <= 65) return "weather-showers";
    if (c >= 71 && c <= 77) return "weather-snow";
    if (c >= 80 && c <= 82) return day ? "weather-showers-scattered-day" : "weather-showers-scattered-night";
    if (c == 85 || c == 86) return "weather-snow-scattered";
    if (c >= 95) return "weather-storm";
    return "weather-none-available";
}

void Weather::refresh()
{
    auto *cfg = Config::instance();
    if (cfg->value("weatherCity").toString().isEmpty()) {
        m_state = "none";
        emit changed();
        return;
    }
    if (m_state != "ok")
        m_state = "loading";
    emit changed();
    QUrl url("https://api.open-meteo.com/v1/forecast");
    QUrlQuery q;
    q.addQueryItem("latitude", QString::number(cfg->value("weatherLat").toDouble(), 'f', 3));
    q.addQueryItem("longitude", QString::number(cfg->value("weatherLon").toDouble(), 'f', 3));
    q.addQueryItem("current", "temperature_2m,apparent_temperature,weather_code,wind_speed_10m,is_day");
    q.addQueryItem("daily", "weather_code,temperature_2m_max,temperature_2m_min");
    q.addQueryItem("timezone", "auto");
    q.addQueryItem("forecast_days", "5");
    if (cfg->value("weatherUnit").toString() == "fahrenheit") {
        q.addQueryItem("temperature_unit", "fahrenheit");
        q.addQueryItem("wind_speed_unit", "mph");
    }
    url.setQuery(q);
    QNetworkRequest req(url);
    req.setTransferTimeout(15000);
    QNetworkReply *reply = m_net->get(req);
    connect(reply, &QNetworkReply::finished, this, [this, reply] {
        reply->deleteLater();
        if (reply->error() != QNetworkReply::NoError) {
            if (m_state != "ok")
                m_state = "error";
            emit changed();
            QTimer::singleShot(5 * 60 * 1000, this, &Weather::refresh);
            return;
        }
        const QJsonObject root = QJsonDocument::fromJson(reply->readAll()).object();
        const QJsonObject cur = root.value("current").toObject();
        const int code = cur.value("weather_code").toInt();
        const bool day = cur.value("is_day").toInt(1) == 1;
        m_temp = qRound(cur.value("temperature_2m").toDouble());
        m_feels = qRound(cur.value("apparent_temperature").toDouble());
        m_desc = describe(code);
        m_icon = iconFor(code, day);
        const bool imperial = Config::instance()->value("weatherUnit").toString() == "fahrenheit";
        m_wind = imperial ? QString("%1 mph").arg(qRound(cur.value("wind_speed_10m").toDouble()))
                          : QString("%1 m/s").arg(qRound(cur.value("wind_speed_10m").toDouble() / 3.6));
        const QJsonObject d = root.value("daily").toObject();
        const QJsonArray dates = d.value("time").toArray(), codes = d.value("weather_code").toArray(),
                         maxs = d.value("temperature_2m_max").toArray(), mins = d.value("temperature_2m_min").toArray();
        m_days.clear();
        for (int i = 0; i < dates.size() && i < 5; ++i) {
            const QDate date = QDate::fromString(dates[i].toString(), Qt::ISODate);
            m_days << QVariantMap{{"name", i == 0 ? QString("Today") : QLocale().dayName(date.dayOfWeek(), QLocale::ShortFormat)},
                                  {"icon", iconFor(codes[i].toInt(), true)},
                                  {"max", qRound(maxs[i].toDouble())},
                                  {"min", qRound(mins[i].toDouble())}};
        }
        m_state = "ok";
        emit changed();
    });
}

void Weather::searchPlace(const QString &query)
{
    if (query.trimmed().size() < 2) {
        m_results.clear();
        emit searchResultsChanged();
        return;
    }
    QUrl url("https://geocoding-api.open-meteo.com/v1/search");
    QUrlQuery q;
    q.addQueryItem("name", query.trimmed());
    q.addQueryItem("count", "6");
    q.addQueryItem("format", "json");
    url.setQuery(q);
    QNetworkReply *reply = m_net->get(QNetworkRequest(url));
    connect(reply, &QNetworkReply::finished, this, [this, reply] {
        reply->deleteLater();
        m_results.clear();
        for (const QJsonValue &v : QJsonDocument::fromJson(reply->readAll()).object().value("results").toArray()) {
            const QJsonObject o = v.toObject();
            QStringList where;
            for (const char *k : {"admin1", "country"})
                if (!o.value(k).toString().isEmpty())
                    where << o.value(k).toString();
            m_results << QVariantMap{{"name", o.value("name").toString()}, {"detail", where.join(", ")},
                                     {"lat", o.value("latitude").toDouble()}, {"lon", o.value("longitude").toDouble()}};
        }
        emit searchResultsChanged();
    });
}

void Weather::choosePlace(const QVariantMap &place)
{
    auto *cfg = Config::instance();
    cfg->set("weatherCity", place.value("name"));
    cfg->set("weatherLat", place.value("lat"));
    cfg->set("weatherLon", place.value("lon"));
    m_results.clear();
    emit searchResultsChanged();
    m_state = "loading";
    refresh();
}
