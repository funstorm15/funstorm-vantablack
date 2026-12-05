#pragma once
#include <QObject>
#include <QVariantList>

// A temporary shelf for files: drop them on the notch, drag them out somewhere else later.
// Only references are kept (paths), never copies. Persists across restarts.
class FileShelf : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList items READ items NOTIFY itemsChanged)
    Q_PROPERTY(int count READ count NOTIFY itemsChanged)
    Q_PROPERTY(QVariantList devices READ devices NOTIFY devicesChanged)

public:
    explicit FileShelf(QObject *parent = nullptr);

    QVariantList items() const;
    int count() const { return m_paths.size(); }
    QVariantList devices() const { return m_devices; }

    Q_INVOKABLE void addUrls(const QVariantList &urls);
    Q_INVOKABLE void remove(const QString &path);
    Q_INVOKABLE void clear();
    Q_INVOKABLE void open(const QString &path);
    Q_INVOKABLE void reveal(const QString &path);
    Q_INVOKABLE QString uriList(const QStringList &paths) const;
    Q_INVOKABLE void refreshDevices();                              // KDE Connect
    Q_INVOKABLE void sendToDevice(const QString &deviceId, const QStringList &paths);
    Q_INVOKABLE QVariantList search(const QString &query) const;

signals:
    void itemsChanged();
    void devicesChanged();
    void sent(const QString &device, int count);

private:
    void save();
    QStringList m_paths;
    QVariantList m_devices;
};
