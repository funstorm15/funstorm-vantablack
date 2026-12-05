#include "ClipboardHistory.h"
#include "Config.h"

#include <KSystemClipboard>
#include <QBuffer>
#include <climits>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMimeData>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSet>
#include <QTimer>

static const qsizetype kMaxText = 200000;

ClipboardHistory::ClipboardHistory(QObject *parent)
    : QObject(parent)
{
    load();
    if (auto *cb = KSystemClipboard::instance()) {
        connect(cb, &KSystemClipboard::changed, this, [this](QClipboard::Mode mode) {
            if (mode == QClipboard::Clipboard)
                // Let the source app finish publishing all formats first.
                QTimer::singleShot(60, this, &ClipboardHistory::onChanged);
        });
    }
}

ClipboardHistory::~ClipboardHistory()
{
    if (Config::instance())
        save();
}

QString ClipboardHistory::classify(const QString &t)
{
    static const QRegularExpression url(R"(^(https?|ftp|file)://\S+$|^www\.\S+\.\S+$)");
    static const QRegularExpression color(R"(^(#[0-9a-fA-F]{3,8}|rgba?\([^)]*\)|hsla?\([^)]*\))$)");
    static const QRegularExpression codeHints(
        R"((\b(function|const|let|var|def|class|import|return|public|private|#include|fn|impl|struct|SELECT|FROM)\b)|[{};]\s*$|=>|::|\$\(|^\s{2,}\S)",
        QRegularExpression::MultilineOption);
    const QString s = t.trimmed();
    if (url.match(s).hasMatch())
        return "link";
    if (color.match(s).hasMatch())
        return "color";
    const int lines = s.count('\n') + 1;
    int hits = 0;
    for (auto it = codeHints.globalMatch(s); it.hasNext() && hits < 3; it.next())
        ++hits;
    if (hits >= 2 || (lines > 1 && hits >= 1))
        return "code";
    return "text";
}

void ClipboardHistory::onChanged()
{
    if (!Config::instance()->value("clipboardEnabled").toBool())
        return;
    auto *cb = KSystemClipboard::instance();
    const QMimeData *md = cb ? cb->mimeData(QClipboard::Clipboard) : nullptr;
    if (!md)
        return;
    // Password managers (KeePassXC, Bitwarden, ...) mark secrets with this hint.
    if (md->data("x-kde-passwordManagerHint") == "secret")
        return;

    Item item;
    item.time = QDateTime::currentMSecsSinceEpoch();
    if (md->hasImage() && !md->hasText()) {
        QImage img = qvariant_cast<QImage>(md->imageData());
        if (img.isNull())
            return;
        if (img.width() > 2400 || img.height() > 2400)
            img = img.scaled(2400, 2400, Qt::KeepAspectRatio, Qt::SmoothTransformation);
        item.kind = "image";
        item.imageSize = img.size();
        item.id = QString::number(m_nextId++);
        m_images.insert(item.id, img);
        item.text = QString("Image %1 × %2").arg(img.width()).arg(img.height());
        add(item);
        return;
    }
    QString text = md->text();
    if (text.trimmed().isEmpty())
        return;
    if (text.size() > kMaxText)
        text.truncate(kMaxText);
    // Our own copy-again: move it to the top instead of duplicating.
    item.kind = classify(text);
    item.text = text;
    add(item);
}

void ClipboardHistory::add(Item item)
{
    if (item.kind != "image") {
        for (int i = 0; i < m_items.size(); ++i) {
            if (m_items[i].kind != "image" && m_items[i].text == item.text) {
                Item existing = m_items.takeAt(i);
                existing.time = item.time;
                m_items.prepend(existing);
                emit itemsChanged();
                return;
            }
        }
        item.id = QString::number(m_nextId++);
    }
    m_items.prepend(item);
    trim();
    emit itemsChanged();
    if (Config::instance()->value("clipboardPersist").toBool())
        save();
}

void ClipboardHistory::trim()
{
    const int max = std::max(10, Config::instance()->value("clipboardMax").toInt());
    int unpinned = 0;
    for (int i = 0; i < m_items.size(); ++i) {
        if (m_items[i].pinned)
            continue;
        if (++unpinned > max) {
            m_images.remove(m_items[i].id);
            m_items.removeAt(i--);
        }
    }
}

QVariantMap ClipboardHistory::toMap(const Item &i) const
{
    QString preview = i.text.left(400);
    preview.replace('\t', "    ");
    return {{"id", i.id}, {"kind", i.kind}, {"text", i.text.left(4000)}, {"preview", preview},
            {"time", i.time}, {"pinned", i.pinned}, {"lines", int(i.text.count('\n') + 1)},
            {"chars", int(i.text.size())}};
}

QVariantList ClipboardHistory::items() const
{
    QVariantList out;
    // Pinned first, then newest.
    for (const Item &i : m_items)
        if (i.pinned)
            out << toMap(i);
    for (const Item &i : m_items)
        if (!i.pinned)
            out << toMap(i);
    return out;
}

QVariantList ClipboardHistory::search(const QString &query) const
{
    QVariantList out;
    for (const Item &i : m_items)
        if (i.kind != "image" && i.text.contains(query, Qt::CaseInsensitive))
            out << toMap(i);
    return out;
}

void ClipboardHistory::copy(const QString &id)
{
    for (const Item &i : m_items) {
        if (i.id != id)
            continue;
        auto *md = new QMimeData;
        if (i.kind == "image")
            md->setImageData(m_images.value(id));
        else
            md->setText(i.text);
        if (auto *cb = KSystemClipboard::instance())
            cb->setMimeData(md, QClipboard::Clipboard);
        else
            delete md;
        return;
    }
}

void ClipboardHistory::remove(const QString &id)
{
    for (int i = 0; i < m_items.size(); ++i)
        if (m_items[i].id == id) {
            m_items.removeAt(i);
            m_images.remove(id);
            emit itemsChanged();
            save();
            return;
        }
}

void ClipboardHistory::togglePin(const QString &id)
{
    for (Item &i : m_items)
        if (i.id == id) {
            i.pinned = !i.pinned;
            emit itemsChanged();
            save();
            return;
        }
}

void ClipboardHistory::clear()
{
    for (int i = 0; i < m_items.size(); ++i)
        if (!m_items[i].pinned) {
            m_images.remove(m_items[i].id);
            m_items.removeAt(i--);
        }
    emit itemsChanged();
    save();
}

// Pinned items always persist; the rest only with "clipboardPersist". Images are stored as PNG.
void ClipboardHistory::save()
{
    const bool all = Config::instance()->value("clipboardPersist").toBool();
    const QString dir = Config::dataDir() + "/clipboard";
    QDir().mkpath(dir);
    QJsonArray arr;
    QSet<QString> keep;
    for (const Item &i : m_items) {
        if (!all && !i.pinned)
            continue;
        QJsonObject o{{"kind", i.kind}, {"text", i.text}, {"time", double(i.time)}, {"pinned", i.pinned}};
        if (i.kind == "image") {
            const QString f = "img-" + i.id + ".png";
            if (!m_written.contains(i.id) && m_images.value(i.id).save(dir + "/" + f, "PNG"))
                m_written.insert(i.id);
            o.insert("file", f);
            keep.insert(f);
        }
        arr.append(o);
    }
    for (const QString &f : QDir(dir).entryList({"img-*.png"}))
        if (!keep.contains(f))
            QFile::remove(dir + "/" + f);
    QSaveFile out(dir + "/history.json");
    if (out.open(QIODevice::WriteOnly)) {
        out.write(QJsonDocument(arr).toJson(QJsonDocument::Compact));
        out.commit();
    }
}

void ClipboardHistory::load()
{
    const QString dir = Config::dataDir() + "/clipboard";
    QFile f(dir + "/history.json");
    if (!f.open(QIODevice::ReadOnly))
        return;
    const QJsonArray arr = QJsonDocument::fromJson(f.readAll()).array();
    for (const QJsonValue &v : arr) {
        const QJsonObject o = v.toObject();
        Item i;
        i.id = QString::number(m_nextId++);
        i.kind = o.value("kind").toString();
        i.text = o.value("text").toString();
        i.time = qint64(o.value("time").toDouble());
        i.pinned = o.value("pinned").toBool();
        if (i.kind == "image") {
            QImage img(dir + "/" + o.value("file").toString());
            if (img.isNull())
                continue;
            i.imageSize = img.size();
            m_images.insert(i.id, img);
        }
        m_items << i;
    }
}

QImage ClipboardImageProvider::requestImage(const QString &id, QSize *size, const QSize &requested)
{
    QImage img = m_h->image(id.section('?', 0, 0));
    if (img.isNull())
        return {};
    // QML often asks for one side only (the other is 0): scale by that side.
    const int rw = requested.width() > 0 ? requested.width() : INT_MAX;
    const int rh = requested.height() > 0 ? requested.height() : INT_MAX;
    if ((rw != INT_MAX || rh != INT_MAX) && (img.width() > rw || img.height() > rh))
        img = img.scaled(QSize(qMin(rw, img.width() * 4), qMin(rh, img.height() * 4)), Qt::KeepAspectRatio, Qt::SmoothTransformation);
    if (size)
        *size = img.size();
    return img;
}
