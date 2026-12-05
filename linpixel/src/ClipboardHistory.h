#pragma once
#include <QHash>
#include <QSet>
#include <QImage>
#include <QObject>
#include <QQuickImageProvider>
#include <QVariantList>

// Clipboard history (text, code, links, images) through KSystemClipboard, which keeps
// working on Wayland while another app has focus. Password-manager entries are skipped.
// In memory by default; pinned items (and optionally everything) persist.
class ClipboardHistory : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList items READ items NOTIFY itemsChanged)
    Q_PROPERTY(int count READ count NOTIFY itemsChanged)

public:
    explicit ClipboardHistory(QObject *parent = nullptr);
    ~ClipboardHistory() override;

    QVariantList items() const;
    int count() const { return m_items.size(); }
    QImage image(const QString &id) const { return m_images.value(id); }

    Q_INVOKABLE void copy(const QString &id);
    Q_INVOKABLE void remove(const QString &id);
    Q_INVOKABLE void togglePin(const QString &id);
    Q_INVOKABLE void clear();          // keeps pinned
    Q_INVOKABLE QVariantList search(const QString &query) const;

signals:
    void itemsChanged();

private:
    struct Item {
        QString id, kind, text; // kind: text | code | link | image | color
        qint64 time = 0;
        bool pinned = false;
        QSize imageSize;
    };
    void onChanged();
    void add(Item item);
    void trim();
    void load();
    void save();
    static QString classify(const QString &text);
    QVariantMap toMap(const Item &i) const;

    QList<Item> m_items;
    QHash<QString, QImage> m_images;
    QSet<QString> m_written;
    QString m_selfSetText;
    qint64 m_selfSetAt = 0;
    quint64 m_nextId = 1;
};

class ClipboardImageProvider : public QQuickImageProvider
{
public:
    explicit ClipboardImageProvider(ClipboardHistory *h)
        : QQuickImageProvider(QQuickImageProvider::Image), m_h(h) {}
    QImage requestImage(const QString &id, QSize *size, const QSize &requested) override;

private:
    ClipboardHistory *m_h;
};
