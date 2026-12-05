#include "FileShelf.h"
#include "Config.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDesktopServices>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QLocale>
#include <QMimeDatabase>
#include <QProcess>
#include <QSaveFile>
#include <QUrl>

FileShelf::FileShelf(QObject *parent)
    : QObject(parent)
{
    QFile f(Config::dataDir() + "/shelf.json");
    if (f.open(QIODevice::ReadOnly))
        for (const QJsonValue &v : QJsonDocument::fromJson(f.readAll()).array())
            m_paths << v.toString();
}

QVariantList FileShelf::items() const
{
    static QMimeDatabase mimes;
    QVariantList out;
    for (const QString &p : m_paths) {
        const QFileInfo fi(p);
        const QMimeType mt = mimes.mimeTypeForFile(fi);
        out << QVariantMap{{"path", p},
                           {"url", QUrl::fromLocalFile(p).toString()},
                           {"name", fi.fileName()},
                           {"exists", fi.exists()},
                           {"isDir", fi.isDir()},
                           {"isImage", mt.name().startsWith("image/") && fi.size() < 40 * 1024 * 1024},
                           {"icon", fi.isDir() ? QString("folder") : mt.iconName()},
                           {"size", fi.isDir() ? QString() : QLocale().formattedDataSize(fi.size(), 1)}};
    }
    return out;
}

void FileShelf::addUrls(const QVariantList &urls)
{
    bool changed = false;
    for (const QVariant &v : urls) {
        const QUrl u = v.toUrl().isValid() ? v.toUrl() : QUrl(v.toString());
        const QString p = u.isLocalFile() ? u.toLocalFile() : (v.toString().startsWith('/') ? v.toString() : QString());
        if (p.isEmpty() || m_paths.contains(p))
            continue;
        m_paths.prepend(p);
        changed = true;
    }
    if (changed) {
        emit itemsChanged();
        save();
    }
}

void FileShelf::remove(const QString &path)
{
    if (m_paths.removeAll(path)) {
        emit itemsChanged();
        save();
    }
}

void FileShelf::clear()
{
    m_paths.clear();
    emit itemsChanged();
    save();
}

void FileShelf::open(const QString &path) { QDesktopServices::openUrl(QUrl::fromLocalFile(path)); }

void FileShelf::reveal(const QString &path)
{
    auto msg = QDBusMessage::createMethodCall("org.freedesktop.FileManager1", "/org/freedesktop/FileManager1",
                                              "org.freedesktop.FileManager1", "ShowItems");
    msg << QStringList{QUrl::fromLocalFile(path).toString()} << QString();
    QDBusConnection::sessionBus().asyncCall(msg);
}

QString FileShelf::uriList(const QStringList &paths) const
{
    QStringList out;
    for (const QString &p : paths)
        out << QUrl::fromLocalFile(p).toString();
    return out.join("\r\n");
}

QVariantList FileShelf::search(const QString &q) const
{
    QVariantList out;
    for (const QVariant &v : items())
        if (v.toMap().value("name").toString().contains(q, Qt::CaseInsensitive))
            out << v;
    return out;
}

void FileShelf::refreshDevices()
{
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p] {
        p->deleteLater();
        m_devices.clear();
        // Output: "<id> <name>" per reachable, paired device.
        for (const QString &line : QString::fromUtf8(p->readAllStandardOutput()).split('\n', Qt::SkipEmptyParts)) {
            const QString id = line.section(' ', 0, 0), name = line.section(' ', 1).trimmed();
            if (!id.isEmpty())
                m_devices << QVariantMap{{"id", id}, {"name", name.isEmpty() ? id : name}};
        }
        emit devicesChanged();
    });
    p->start("kdeconnect-cli", {"--list-available", "--id-name-only"});
}

void FileShelf::sendToDevice(const QString &deviceId, const QStringList &paths)
{
    for (const QString &path : paths)
        QProcess::startDetached("kdeconnect-cli", {"-d", deviceId, "--share", path});
    QString name = deviceId;
    for (const QVariant &d : m_devices)
        if (d.toMap().value("id") == deviceId)
            name = d.toMap().value("name").toString();
    emit sent(name, paths.size());
}

void FileShelf::save()
{
    QSaveFile f(Config::dataDir() + "/shelf.json");
    if (f.open(QIODevice::WriteOnly)) {
        f.write(QJsonDocument(QJsonArray::fromStringList(m_paths)).toJson(QJsonDocument::Compact));
        f.commit();
    }
}
