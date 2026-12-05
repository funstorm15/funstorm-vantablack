#include "Shell.h"
#include "Config.h"

#include <KGlobalAccel>
#include <KWindowEffects>
#include <LayerShellQt/Window>

#include <QAction>
#include <QApplication>
#include <QClipboard>
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QIcon>
#include <QMenu>
#include <QPainterPath>
#include <QProcess>
#include <QQuickWindow>
#include <QRegion>
#include <QSaveFile>
#include <QScreen>
#include <QStandardPaths>
#include <QSystemTrayIcon>
#include <QTimer>
#include <QUrl>
#include <QJsonDocument>
#include <QJsonObject>

namespace {
// layer-shell-qt before 6.5 (Debian 13 ships 6.3) has no setScreen/screen/setActivateOnShow.
// There the surface goes on QWindow::screen(), so set that instead.
template<typename W>
void lsSetScreen(W *ls, QWindow *w, QScreen *s)
{
    if constexpr (requires { ls->setScreen(s); })
        ls->setScreen(s);
    else
        w->setScreen(s);
}
template<typename W>
QScreen *lsScreen(W *ls, QWindow *w)
{
    if constexpr (requires { ls->screen(); })
        return ls->screen();
    else
        return w->screen();
}
template<typename W>
void lsNoActivateOnShow(W *ls)
{
    if constexpr (requires { ls->setActivateOnShow(false); })
        ls->setActivateOnShow(false);
}
} // namespace

static const char *kScriptName = "linpixel-watch";

Shell::Shell(QObject *parent)
    : QObject(parent)
{
    connect(qApp, &QGuiApplication::screenAdded, this, &Shell::screensChanged);
    connect(qApp, &QGuiApplication::screenRemoved, this, [this] {
        emit screensChanged();
        QTimer::singleShot(300, this, &Shell::applyScreen);
    });
    setupShortcuts();
    setupTray();
    QTimer::singleShot(400, this, &Shell::loadKWinScript);
    QTimer::singleShot(600, this, &Shell::applyQuietSystem);
    connect(Config::instance(), &Config::settingChanged, this, [this](const QString &k) {
        if (k == "quietSystem") {
            loadKWinScript();
            applyQuietSystem();
        }
    });
}

Shell::~Shell()
{
    shutdown();
}

QString Shell::version() const { return QCoreApplication::applicationVersion(); }

QString Shell::executable() const
{
    // Prefer the installed copy so hooks and autostart survive rebuilds in the source tree.
    const QString installed = QDir::homePath() + "/.local/bin/linpixel";
    return QFileInfo::exists(installed) ? installed : QCoreApplication::applicationFilePath();
}

bool Shell::kdeConnect() const
{
    return !QStandardPaths::findExecutable("kdeconnect-cli").isEmpty();
}

QStringList Shell::screens() const
{
    QStringList out;
    for (QScreen *s : QGuiApplication::screens())
        out << s->name();
    return out;
}

static QScreen *chosenScreen()
{
    const QString name = Config::instance()->value("screen").toString();
    for (QScreen *s : QGuiApplication::screens())
        if (s->name() == name)
            return s;
    return QGuiApplication::primaryScreen();
}

void Shell::attach(QQuickWindow *window)
{
    m_window = window;
    window->setColor(Qt::transparent);
    window->setFlag(Qt::FramelessWindowHint);
    if (auto *ls = LayerShellQt::Window::get(window)) {
        // "dock", not a custom scope: KWin maps unknown scopes to a *normal* window, which tiling
        // scripts (Krohnkite, Polonium) then tile into the middle of the screen, and which
        // Show Desktop / Peek at Desktop (Meta+D) hides. Docks are left alone by both.
        ls->setScope(QStringLiteral("dock"));
        ls->setLayer(LayerShellQt::Window::LayerOverlay);
        ls->setAnchors(LayerShellQt::Window::AnchorTop);
        ls->setExclusiveZone(-1);
        // No keyboard focus while collapsed: otherwise KWin keeps the notch in its focus chain and
        // hands it the focus when a window is closed or minimized, instead of the window behind.
        ls->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityNone);
        lsNoActivateOnShow(ls);
        lsSetScreen(ls, m_window, chosenScreen());
    }
    window->setMask(QRegion(0, 0, 1, 1));
    window->show();
}

void Shell::applyScreen()
{
    if (!m_window)
        return;
    if (auto *ls = LayerShellQt::Window::get(m_window)) {
        QScreen *s = chosenScreen();
        if (lsScreen(ls, m_window) == s && m_window->isVisible())
            return;
        m_window->hide();
        // Layers first, so they stack under the notch window again.
        for (const auto &w : std::as_const(m_layers)) {
            if (!w)
                continue;
            w->hide();
            if (auto *lls = LayerShellQt::Window::get(w))
                lsSetScreen(lls, w.data(), s);
            w->show();
            const QRegion r = m_layerBlur.value(w);
            if (!r.isEmpty())
                KWindowEffects::enableBlurBehind(w, true, r);
        }
        lsSetScreen(ls, m_window, s);
        m_window->show();
        if (m_lastBlur)
            KWindowEffects::enableBlurBehind(m_window, true, m_window->mask());
    }
}

static QRegion shapeRegion(qreal x, qreal y, qreal w, qreal h, qreal radius, bool flatTop)
{
    if (w <= 0 || h <= 0)
        return {};
    const QRectF r(x, y, w, h);
    QPainterPath path;
    path.addRoundedRect(r, radius, radius);
    if (flatTop) // the notch shape: square top corners joined to the screen edge
        path.addRect(QRectF(x, y, w, std::min(h, radius + 1)));
    return QRegion(path.simplified().toFillPolygon().toPolygon());
}

void Shell::setInput(qreal x, qreal y, qreal w, qreal h, qreal radius, bool flatTop)
{
    if (!m_window)
        return;
    const QRegion region = shapeRegion(x, y, w, h, radius, flatTop);
    const QRegion mask = region.isEmpty() ? QRegion(0, 0, 1, 1) : region;
    if (mask != m_window->mask())
        m_window->setMask(mask);
    m_lastRect = QRectF(x, y, w, h);
}

void Shell::setBlur(qreal x, qreal y, qreal w, qreal h, qreal radius, bool flatTop, bool on)
{
    if (!m_window || (!on && !m_lastBlur))
        return;
    KWindowEffects::enableBlurBehind(m_window, on, on ? shapeRegion(x, y, w, h, radius, flatTop) : QRegion());
    m_lastBlur = on;
}

void Shell::attachLayer(QQuickWindow *window, const QString &scope)
{
    if (!window)
        return;
    window->setColor(Qt::transparent);
    window->setFlags(window->flags() | Qt::FramelessWindowHint | Qt::WindowTransparentForInput | Qt::WindowDoesNotAcceptFocus);
    if (auto *ls = LayerShellQt::Window::get(window)) {
        ls->setScope(scope);
        ls->setLayer(LayerShellQt::Window::LayerOverlay);
        ls->setAnchors(LayerShellQt::Window::AnchorTop);
        ls->setExclusiveZone(-1);
        ls->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityNone);
        lsNoActivateOnShow(ls);
        lsSetScreen(ls, window, chosenScreen());
    }
    window->show();
    m_layers << window;
}

void Shell::attachLauncher(QQuickWindow *window)
{
    if (!window)
        return;
    window->setColor(Qt::transparent);
    window->setFlags(window->flags() | Qt::FramelessWindowHint);
    if (auto *ls = LayerShellQt::Window::get(window)) {
        ls->setScope(QStringLiteral("linpixel-launcher"));
        ls->setLayer(LayerShellQt::Window::LayerOverlay);
        ls->setAnchors(LayerShellQt::Window::Anchors(LayerShellQt::Window::AnchorTop | LayerShellQt::Window::AnchorBottom
                                                     | LayerShellQt::Window::AnchorLeft | LayerShellQt::Window::AnchorRight));
        ls->setExclusiveZone(-1);
        ls->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityExclusive);
        lsSetScreen(ls, window, chosenScreen());
    }
}

void Shell::setLayerBlur(QQuickWindow *window, const QVariantList &rects, qreal radius, bool flatTop)
{
    if (!window)
        return;
    QRegion region;
    for (const QVariant &v : rects) {
        // A rect, or a map {x, y, width, height, radius} with its own corner radius.
        QRectF r;
        qreal rad = radius;
        if (v.typeId() == QMetaType::QVariantMap) {
            const QVariantMap m = v.toMap();
            r = QRectF(m.value("x").toReal(), m.value("y").toReal(), m.value("width").toReal(), m.value("height").toReal());
            rad = m.value("radius", radius).toReal();
        } else {
            r = v.toRectF();
        }
        region += shapeRegion(r.x(), r.y(), r.width(), r.height(), std::min({rad, r.height() / 2, r.width() / 2}), flatTop);
    }
    auto it = m_layerBlur.find(window);
    if (it != m_layerBlur.end() && *it == region)
        return;
    m_layerBlur[window] = region;
    KWindowEffects::enableBlurBehind(window, !region.isEmpty(), region);
    // Blur state is applied on the surface's next commit. These layers draw nothing, so nothing
    // else would commit: render a frame now or the blur keeps its old shape (e.g. full size
    // after the island has shrunk back to the pill).
    window->update();
}

void Shell::grabKeyboard(bool grab)
{
    if (!m_window || m_grabbed == grab)
        return;
    m_grabbed = grab;
    applyKeyboard();
    if (grab)
        m_window->requestActivate();
    emit keyboardGrabbedChanged();
}

void Shell::setKeyboardEnabled(bool on)
{
    if (m_keyboardEnabled == on)
        return;
    m_keyboardEnabled = on;
    applyKeyboard();
    if (!on)
        QTimer::singleShot(60, this, [this] { if (!m_keyboardEnabled) handFocusBack(); });
    emit keyboardGrabbedChanged();
}

// Exclusive for a moment after a hotkey open, on demand while the panel is open (so clicking a
// text field works), and none while collapsed. Dropping to none makes KWin pass the focus on to
// the next window if the notch had it.
void Shell::applyKeyboard()
{
    auto *ls = m_window ? LayerShellQt::Window::get(m_window) : nullptr;
    if (!ls)
        return;
    ls->setKeyboardInteractivity(m_grabbed ? LayerShellQt::Window::KeyboardInteractivityExclusive
                                 : m_keyboardEnabled ? LayerShellQt::Window::KeyboardInteractivityOnDemand
                                                     : LayerShellQt::Window::KeyboardInteractivityNone);
}

// KWin keeps a layer surface "active" after it stops taking the keyboard, so typing would go
// nowhere. When the notch collapses while it has the focus, give it to the topmost window
// on the current desktop (the one the person sees behind the notch).
static QDBusInterface kwinScripting();

void Shell::handFocusBack()
{
    // Qt does not always hear about the focus a layer surface gets, so this runs on every collapse
    // and the script itself checks that the notch is what KWin considers active.
    static const QString name = QStringLiteral("linpixel-refocus");
    static QString path;
    if (path.isEmpty())
        path = writeScript(name, QStringLiteral(R"JS(
const a = workspace.activeWindow;
if (a && String(a.resourceClass) === "linpixel") {
    const s = workspace.stackingOrder;
    for (let i = s.length - 1; i >= 0; i--) {
        const w = s[i];
        if (!w.normalWindow || w.minimized || w.deleted || !w.wantsInput || String(w.resourceClass) === "linpixel")
            continue;
        if (!w.onAllDesktops && w.desktops.length && w.desktops.indexOf(workspace.currentDesktop) < 0)
            continue;
        if (w.activities.length && w.activities.indexOf(workspace.currentActivity) < 0)
            continue;
        workspace.activeWindow = w;
        break;
    }
}
)JS"));
    // A fresh name each time: KWin unloads scripts lazily, so reloading the same name right away
    // is refused while the previous copy is still around.
    static int serial = 0;
    const QString id = name + QString::number(++serial);
    auto iface = kwinScripting();
    iface.asyncCall("loadScript", path, id);
    iface.asyncCall("start");
    QTimer::singleShot(2000, this, [id] { kwinScripting().asyncCall("unloadScript", id); });
}

// ---------------------------------------------------------------- shortcuts, tray

void Shell::setupShortcuts()
{
    struct Def { const char *id; const char *text; QKeySequence key; std::function<void()> run; };
    const QList<Def> defs = {
        {"toggle", "Toggle linPixel panel", QKeySequence(Qt::CTRL | Qt::ALT | Qt::Key_N), [this] { emit toggleRequested(QString()); }},
        {"clipboard", "Open clipboard history", QKeySequence(Qt::CTRL | Qt::ALT | Qt::Key_V), [this] { emit toggleRequested("clipboard"); }},
        {"files", "Open file shelf", QKeySequence(), [this] { emit toggleRequested("files"); }},
        {"agents", "Open agents", QKeySequence(), [this] { emit toggleRequested("agents"); }},
        {"lyrics", "Fullscreen lyrics", QKeySequence(), [this] { emit lyricsRequested(); }},
        {"launcher", "Open app launcher", QKeySequence(Qt::Key_Meta), [this] { emit launcherRequested(); }},
    };
    for (const Def &d : defs) {
        auto *a = new QAction(QString::fromLatin1(d.text), this);
        a->setObjectName(QString::fromLatin1(d.id));
        a->setProperty("componentName", QStringLiteral("linpixel"));
        a->setProperty("componentDisplayName", QStringLiteral("linPixel"));
        KGlobalAccel::self()->setDefaultShortcut(a, d.key.isEmpty() ? QList<QKeySequence>{} : QList<QKeySequence>{d.key});
        KGlobalAccel::self()->setShortcut(a, d.key.isEmpty() ? QList<QKeySequence>{} : QList<QKeySequence>{d.key});
        connect(a, &QAction::triggered, this, d.run);
        m_actions << a;
    }
}

void Shell::setupTray()
{
    m_tray = new QSystemTrayIcon(QIcon(":/assets/linpixel.svg"), this);
    m_tray->setToolTip("linPixel");
    auto *menu = new QMenu();
    menu->addAction(QIcon::fromTheme("view-visible"), "Open panel", this, [this] { emit toggleRequested(QString()); });
    menu->addAction(QIcon::fromTheme("view-media-lyrics"), "Fullscreen lyrics", this, [this] { emit lyricsRequested(); });
    menu->addAction(QIcon::fromTheme("configure"), "Settings", this, [this] { emit settingsRequested(); });
    menu->addSeparator();
    menu->addAction(QIcon::fromTheme("view-refresh"), "Restart", this, &Shell::restart);
    menu->addAction(QIcon::fromTheme("application-exit"), "Quit", this, &Shell::quit);
    m_tray->setContextMenu(menu);
    connect(m_tray, &QSystemTrayIcon::activated, this, [this](QSystemTrayIcon::ActivationReason r) {
        if (r == QSystemTrayIcon::Trigger)
            emit toggleRequested(QString());
    });
    m_tray->show();
}

// ---------------------------------------------------------------- KWin bridge

QString Shell::writeScript(const QString &name, const QString &source) const
{
    const QString path = Config::cacheDir() + "/" + name + ".js";
    QSaveFile f(path);
    if (f.open(QIODevice::WriteOnly)) {
        f.write(source.toUtf8());
        f.commit();
    }
    return path;
}

static QDBusInterface kwinScripting()
{
    return QDBusInterface("org.kde.KWin", "/Scripting", "org.kde.kwin.Scripting", QDBusConnection::sessionBus());
}

void Shell::loadKWinScript()
{
    // Reports the active window's fullscreen state back to us, event driven (no polling).
    const QString src = QStringLiteral(R"JS(
function report() {
    const w = workspace.activeWindow;
    const fs = !!(w && w.fullScreen && !w.desktopWindow && !w.dock);
    callDBus("io.linpixel.app", "/Bridge", "io.linpixel.Bridge", "Fullscreen", fs, w ? String(w.resourceClass) : "");
}
const hideOsd = %1;
function quiet(w) { if (hideOsd && w && w.onScreenDisplay) w.opacity = 0; }
function watch(w) { if (w) { w.fullScreenChanged.connect(report); quiet(w); } }
workspace.windowList().forEach(watch);
workspace.windowAdded.connect(watch);
workspace.windowActivated.connect(report);
workspace.windowRemoved.connect(report);
report();
)JS").arg(Config::instance()->value("quietSystem").toBool() ? "true" : "false");
    const QString path = writeScript(kScriptName, src);
    auto iface = kwinScripting();
    iface.call("unloadScript", QString::fromLatin1(kScriptName));
    iface.call("loadScript", path, QString::fromLatin1(kScriptName));
    iface.call("start");
}

void Shell::unloadKWinScript()
{
    auto iface = kwinScripting();
    iface.call("unloadScript", QString::fromLatin1(kScriptName));
    // Give any OSD window we made invisible its opacity back.
    const QString name = QStringLiteral("linpixel-restore");
    const QString path = writeScript(name, "workspace.windowList().forEach(w => { if (w.onScreenDisplay) w.opacity = 1; });");
    iface.call("loadScript", path, name);
    iface.call("start");
    iface.call("unloadScript", name);
}

static QString readKConfig(const QString &file, const QString &group, const QString &key)
{
    QProcess p;
    p.start("kreadconfig6", {"--file", file, "--group", group, "--key", key});
    p.waitForFinished(2000);
    return QString::fromUtf8(p.readAllStandardOutput()).trimmed();
}

static void writeKConfig(const QString &file, const QString &group, const QString &key, const QString &value)
{
    QStringList args{"--notify", "--file", file, "--group", group, "--key", key};
    if (value.isEmpty())
        args << "--delete" << "";
    else
        args << "--type" << "bool" << value;
    QProcess::execute("kwriteconfig6", args);
}

// Event sounds (kdeglobals [Sounds] Enable) and the volume-change pop (plasmaparc AudioFeedback)
// are switched off while linPixel runs. The original values are kept in a backup file, so they
// are restored on quit, and on the next start after a crash.
void Shell::applyQuietSystem()
{
    const bool on = Config::instance()->value("quietSystem").toBool() && !m_shutDown;
    const QString backup = Config::dataDir() + "/quiet-backup.json";
    if (on && !QFileInfo::exists(backup)) {
        const QJsonObject o{{"sounds", readKConfig("kdeglobals", "Sounds", "Enable")},
                            {"feedback", readKConfig("plasmaparc", "General", "AudioFeedback")}};
        QSaveFile f(backup);
        if (f.open(QIODevice::WriteOnly)) {
            f.write(QJsonDocument(o).toJson());
            f.commit();
        }
        writeKConfig("kdeglobals", "Sounds", "Enable", "false");
        writeKConfig("plasmaparc", "General", "AudioFeedback", "false");
    } else if (!on && QFileInfo::exists(backup)) {
        QFile f(backup);
        QJsonObject o;
        if (f.open(QIODevice::ReadOnly))
            o = QJsonDocument::fromJson(f.readAll()).object();
        f.close();
        writeKConfig("kdeglobals", "Sounds", "Enable", o.value("sounds").toString());
        writeKConfig("plasmaparc", "General", "AudioFeedback", o.value("feedback").toString());
        QFile::remove(backup);
    }
}

void Shell::setFullscreen(bool on, const QString &app)
{
    if (on == m_fullscreen && app == m_activeApp)
        return;
    m_fullscreen = on;
    m_activeApp = app;
    emit fullscreenChanged();
}

void Shell::focusPids(const QVariantList &pids)
{
    QStringList list;
    for (const QVariant &p : pids)
        if (p.toInt() > 1)
            list << QString::number(p.toInt());
    if (list.isEmpty())
        return;
    const QString name = QStringLiteral("linpixel-focus");
    const QString src = QStringLiteral(R"JS(
const pids = [%1];
const all = workspace.windowList();
for (const pid of pids) {
    const w = all.find(x => x.pid === pid && x.normalWindow);
    if (w) { if (w.minimized) w.minimized = false; workspace.activeWindow = w; break; }
}
)JS").arg(list.join(','));
    const QString path = writeScript(name, src);
    auto iface = kwinScripting();
    iface.call("unloadScript", name);
    iface.call("loadScript", path, name);
    iface.call("start");
    QTimer::singleShot(1500, this, [name] { kwinScripting().call("unloadScript", name); });
}

// ---------------------------------------------------------------- helpers

bool Shell::hasIcon(const QString &name) const
{
    return !name.isEmpty() && QIcon::hasThemeIcon(name);
}

QString Shell::glyph(const QString &name) const
{
    if (name.isEmpty() || name.startsWith('/') || name.contains(':'))
        return name;
    auto it = m_glyphs.constFind(name);
    if (it != m_glyphs.constEnd())
        return *it;
    QString found = name;
    static const QStringList contexts = {"actions", "status", "places", "devices", "apps", "preferences", "mimetypes", "categories", "emblems"};
    static const QStringList sizes = {"22", "24", "16", "32"};
    for (const QString &ctx : contexts) {
        for (const QString &size : sizes) {
            const QString f = QStringLiteral("/usr/share/icons/breeze/%1/%2/%3.svg").arg(ctx, size, name);
            if (QFileInfo::exists(f)) {
                found = QUrl::fromLocalFile(f).toString();
                goto done;
            }
        }
    }
done:
    m_glyphs.insert(name, found);
    return found;
}

void Shell::playSound(const QString &name)
{
    const QStringList dirs = {"/usr/share/sounds/ocean/stereo/", "/usr/share/sounds/freedesktop/stereo/"};
    for (const QString &d : dirs) {
        const QString f = d + name + ".oga";
        if (QFileInfo::exists(f)) {
            QProcess::startDetached("paplay", {f});
            return;
        }
    }
}

QString Shell::readFile(const QString &name) const
{
    QFile f(Config::dataDir() + "/" + QFileInfo(name).fileName());
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
}

void Shell::writeFile(const QString &name, const QString &text)
{
    QSaveFile f(Config::dataDir() + "/" + QFileInfo(name).fileName());
    if (f.open(QIODevice::WriteOnly)) {
        f.write(text.toUtf8());
        f.commit();
    }
}

void Shell::openUrl(const QString &url)
{
    QDesktopServices::openUrl(QUrl::fromUserInput(url));
}

void Shell::copyText(const QString &text)
{
    QGuiApplication::clipboard()->setText(text);
}

void Shell::setAutostart(bool on)
{
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/autostart";
    const QString file = dir + "/linpixel.desktop";
    if (!on) {
        QFile::remove(file);
        return;
    }
    QDir().mkpath(dir);
    QSaveFile f(file);
    if (f.open(QIODevice::WriteOnly)) {
        f.write(QStringLiteral("[Desktop Entry]\nType=Application\nName=linPixel\nComment=Dynamic notch for KDE Plasma\n"
                               "Exec=%1\nIcon=linpixel\nX-KDE-autostart-phase=2\nTerminal=false\n").arg(executable()).toUtf8());
        f.commit();
    }
}

void Shell::runDetached(const QString &program, const QStringList &args)
{
    QProcess::startDetached(program, args);
}

void Shell::shutdown()
{
    if (m_shutDown)
        return;
    m_shutDown = true;
    unloadKWinScript();
    applyQuietSystem(); // restores sounds
}

void Shell::quit()
{
    shutdown();
    qApp->quit();
}

void Shell::restart()
{
    shutdown();
    QProcess::startDetached(QCoreApplication::applicationFilePath(), {"--wait-for-exit"});
    qApp->quit();
}
