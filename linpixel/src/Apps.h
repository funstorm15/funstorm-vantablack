#pragma once
#include <QObject>
#include <QVariantList>

// Installed applications (.desktop files) for the launcher: names, icons, categories, launch
// counts. Read on start and again whenever an applications directory changes.
class Apps : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList all READ all NOTIFY changed)
    Q_PROPERTY(QStringList recent READ recent NOTIFY recentChanged)
    Q_PROPERTY(QStringList categories READ categories NOTIFY changed)
public:
    explicit Apps(QObject *parent = nullptr);
    QVariantList all() const { return m_all; }
    QStringList recent() const;
    QStringList categories() const { return m_categories; }

    // Apps matching a search string (name, generic name, keywords, exec) or, with an empty
    // query, a category ("" = all, "recent" = most used first).
    Q_INVOKABLE QVariantList filter(const QString &query, const QString &category) const;
    Q_INVOKABLE void launch(const QString &id);
    Q_INVOKABLE void reload();

signals:
    void changed();
    void recentChanged();
    void launched();

private:
    QVariantList m_all;
    QStringList m_categories;
};
