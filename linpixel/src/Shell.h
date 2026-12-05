#pragma once
#include <QObject>
#include <QPointer>
#include <QRectF>
#include <QVariant>
#include <QHash>

class QQuickWindow;
class QSystemTrayIcon;
class QAction;

// Owns the notch window plumbing (layer shell, input region, blur, screen), global
// shortcuts, the tray icon, autostart and the KWin bridge (fullscreen detection,
// focusing an app by pid). Exposed to QML as `Shell`.
class Shell : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool fullscreenActive READ fullscreenActive NOTIFY fullscreenChanged)
    Q_PROPERTY(QString activeApp READ activeApp NOTIFY fullscreenChanged)
    Q_PROPERTY(QStringList screens READ screens NOTIFY screensChanged)
    Q_PROPERTY(QString version READ version CONSTANT)
    Q_PROPERTY(QString executable READ executable CONSTANT)
    Q_PROPERTY(bool kdeConnect READ kdeConnect CONSTANT)
    Q_PROPERTY(bool keyboardGrabbed READ keyboardGrabbed NOTIFY keyboardGrabbedChanged)
    // Whether the notch may take keyboard focus at all (true only while the panel is open).
    Q_PROPERTY(bool keyboardEnabled READ keyboardEnabled WRITE setKeyboardEnabled NOTIFY keyboardGrabbedChanged)

public:
    explicit Shell(QObject *parent = nullptr);
    ~Shell() override;

    void attach(QQuickWindow *window);

    bool fullscreenActive() const { return m_fullscreen; }
    QString activeApp() const { return m_activeApp; }
    QStringList screens() const;
    QString version() const;
    QString executable() const;
    bool kdeConnect() const;
    bool keyboardGrabbed() const { return m_grabbed; }

    // Interactive area of the notch window, in window coordinates. Everything outside
    // is click-through. The same rounded shape is blurred behind when `blur` is set.
    Q_INVOKABLE void setInput(qreal x, qreal y, qreal w, qreal h, qreal radius, bool flatTop);
    Q_INVOKABLE void setBlur(qreal x, qreal y, qreal w, qreal h, qreal radius, bool flatTop, bool on);
    // Extra click-through layer windows stacked under the notch window, in the order attached:
    // a "dock"-typed one for the clear liquid-glass body and a "tooltip"-typed one for frosted
    // cards. Typed so a glass KWin effect can treat them differently. They draw nothing.
    Q_INVOKABLE void attachLayer(QQuickWindow *window, const QString &scope);
    // Full-screen overlay that takes the keyboard while shown (the app launcher).
    Q_INVOKABLE void attachLauncher(QQuickWindow *window);
    // Blur behind `window`: rounded rects (QRectF, or maps {x, y, width, height, radius} with their
    // own radius; `radius` is the default). Empty turns it off.
    Q_INVOKABLE void setLayerBlur(QQuickWindow *window, const QVariantList &rects, qreal radius, bool flatTop);
    Q_INVOKABLE void grabKeyboard(bool grab);
    bool keyboardEnabled() const { return m_keyboardEnabled; }
    void setKeyboardEnabled(bool on);
    Q_INVOKABLE void applyScreen();
    // While on: Plasma's OSD popups are hidden (the notch shows them) and system event sounds are muted.
    Q_INVOKABLE void applyQuietSystem();

    // A monochrome UI glyph from Breeze (consistent whatever icon theme is active), or the name itself.
    Q_INVOKABLE QString glyph(const QString &name) const;
    Q_INVOKABLE bool hasIcon(const QString &name) const;
    Q_INVOKABLE void playSound(const QString &name);
    Q_INVOKABLE QString readFile(const QString &name) const;          // inside the data dir
    Q_INVOKABLE void writeFile(const QString &name, const QString &text);
    Q_INVOKABLE void openUrl(const QString &url);
    Q_INVOKABLE void setAutostart(bool on);
    Q_INVOKABLE void focusPids(const QVariantList &pids);
    Q_INVOKABLE void copyText(const QString &text);
    Q_INVOKABLE void runDetached(const QString &program, const QStringList &args);
    Q_INVOKABLE void quit();
    void shutdown();
    Q_INVOKABLE void restart();

    // Called by the D-Bus bridge (KWin script).
    void setFullscreen(bool on, const QString &app);

signals:
    void fullscreenChanged();
    void screensChanged();
    void keyboardGrabbedChanged();
    void toggleRequested(const QString &tab);
    void settingsRequested();
    void lyricsRequested();
    void launcherRequested();

private:
    void setupShortcuts();
    void setupTray();
    void loadKWinScript();
    void unloadKWinScript();
    QString writeScript(const QString &name, const QString &source) const;

    QPointer<QQuickWindow> m_window;
    QList<QPointer<QQuickWindow>> m_layers;
    QHash<QQuickWindow *, QRegion> m_layerBlur;
    QSystemTrayIcon *m_tray = nullptr;
    QList<QAction *> m_actions;
    bool m_fullscreen = false;
    bool m_grabbed = false;
    bool m_keyboardEnabled = false;
    void applyKeyboard();
    void handFocusBack();
    QString m_activeApp;
    QRectF m_lastRect;
    bool m_lastBlur = false;
    bool m_shutDown = false;
    mutable QHash<QString, QString> m_glyphs;
};
