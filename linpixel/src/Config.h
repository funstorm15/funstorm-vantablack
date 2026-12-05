#pragma once
#include <QQmlPropertyMap>
#include <QTimer>

// All user settings, bindable from QML as Config.<key>. Writes from QML or C++ are
// saved to ~/.config/linpixel/config.json after a short debounce (atomic write).
class Config : public QQmlPropertyMap
{
    Q_OBJECT
public:
    explicit Config(QObject *parent = nullptr);
    ~Config() override;
    static Config *instance();

    Q_INVOKABLE void set(const QString &key, const QVariant &value);
    Q_INVOKABLE QVariant get(const QString &key, const QVariant &fallback = {}) const;
    Q_INVOKABLE void resetAll();

    static QString configDir();
    static QString dataDir();
    static QString cacheDir();

signals:
    void settingChanged(const QString &key);

private:
    void load();
    void save();
    QVariantMap defaults() const;
    QTimer m_saveTimer;
};
