#include "AdMute.h"
#include "Agents.h"
#include "BurnIt.h"
#include "Spectrum.h"
#include "Bridge.h"
#include "Apps.h"
#include "ClipboardHistory.h"
#include "Config.h"
#include "FileShelf.h"
#include "Media.h"
#include "Notifications.h"
#include "Shell.h"
#include "SystemControls.h"
#include "SystemStats.h"
#include "Volume.h"
#include "Weather.h"

#include <QApplication>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QElapsedTimer>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QTextStream>
#include <QThread>
#include <cstdio>
#include <csignal>
#include <QIcon>
#include <QFontDatabase>

static const char *kService = "io.linpixel.app";
static const char *kVersion = "1.0.0";

static int sendToRunning(const QString &method, const QVariantList &args, bool quiet = false)
{
    auto bus = QDBusConnection::sessionBus();
    if (!bus.interface()->isServiceRegistered(kService)) {
        if (!quiet)
            fprintf(stderr, "linpixel is not running\n");
        return 3;
    }
    auto msg = QDBusMessage::createMethodCall(kService, "/Bridge", "io.linpixel.Bridge", method);
    msg.setArguments(args);
    const QDBusMessage reply = bus.call(msg, QDBus::Block, 3000);
    return reply.type() == QDBusMessage::ErrorMessage ? 4 : 0;
}

static void printHelp()
{
    printf("linPixel %s - a dynamic notch for KDE Plasma\n\n"
           "Usage:\n"
           "  linpixel                         start (or toggle the panel if already running)\n"
           "  linpixel toggle [tab]            open/close the panel, optionally on a tab\n"
           "                                   tabs: home media clipboard files agents notifications\n"
           "  linpixel settings                open settings\n"
           "  linpixel notify TITLE [BODY] [--app NAME] [--icon NAME|PATH] [--level info|success|warning|error]\n"
           "                  [--url URL] [--id ID] [--ttl SECONDS]\n"
           "  linpixel notify --json '{\"title\":\"...\"}'\n"
           "  linpixel agent                   Claude Code hook (reads the hook event on stdin)\n"
           "  linpixel quit\n",
           kVersion);
}

static int runNotify(const QStringList &args)
{
    QJsonObject o;
    QStringList positional;
    QJsonArray actions;
    for (int i = 0; i < args.size(); ++i) {
        const QString a = args[i];
        auto next = [&]() { return i + 1 < args.size() ? args[++i] : QString(); };
        if (a == "--json")
            o = QJsonDocument::fromJson(next().toUtf8()).object();
        else if (a == "--app") o["app"] = next();
        else if (a == "--icon") o["icon"] = next();
        else if (a == "--level") o["level"] = next();
        else if (a == "--id") o["id"] = next();
        else if (a == "--ttl") o["ttl"] = next().toInt();
        else if (a == "--url") actions.append(QJsonObject{{"label", "Open"}, {"url", next()}});
        else if (a == "--help" || a == "-h") { printHelp(); return 0; }
        else positional << a;
    }
    if (!positional.isEmpty()) o["title"] = positional.value(0);
    if (positional.size() > 1) o["body"] = positional.mid(1).join(' ');
    if (!actions.isEmpty()) o["actions"] = actions;
    if (o.value("title").toString().isEmpty() && o.value("op").toString().isEmpty()) {
        fprintf(stderr, "notify: a title is required\n");
        return 4;
    }
    if (o.value("app").toString().isEmpty())
        o["app"] = "Terminal";
    return sendToRunning("Notify", {QString::fromUtf8(QJsonDocument(o).toJson(QJsonDocument::Compact))});
}

// The Claude Code hook. Must be fast and must never fail the agent: always exits 0.
static int runAgentHook()
{
    QFile in;
    if (!in.open(stdin, QIODevice::ReadOnly))
        return 0;
    const QByteArray data = in.readAll();
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected() || !bus.interface()->isServiceRegistered(kService))
        return 0;
    auto msg = QDBusMessage::createMethodCall(kService, "/Bridge", "io.linpixel.Bridge", "AgentEvent");
    msg << Agents::hookLine(data);
    bus.call(msg, QDBus::Block, 800);
    return 0;
}

int main(int argc, char *argv[])
{
    QStringList args;
    for (int i = 1; i < argc; ++i)
        args << QString::fromLocal8Bit(argv[i]);
    const QString verb = args.value(0);

    if (verb == "--help" || verb == "-h" || verb == "help") {
        printHelp();
        return 0;
    }
    if (verb == "--version") {
        printf("linpixel %s\n", kVersion);
        return 0;
    }
    if (verb == "notify" || verb == "agent" || verb == "toggle" || verb == "settings" || verb == "quit") {
        QCoreApplication core(argc, argv);
        if (verb == "notify")
            return runNotify(args.mid(1));
        if (verb == "agent")
            return runAgentHook();
        if (verb == "toggle")
            return sendToRunning("Toggle", {args.value(1)});
        if (verb == "settings")
            return sendToRunning("OpenSettings", {});
        return sendToRunning("Quit", {}, true);
    }

    QApplication::setDesktopFileName("linpixel");
    QApplication app(argc, argv);
    app.setApplicationName("linpixel");
    // Geist (SIL OFL, see assets/fonts/OFL-Geist.txt): a clean UI face for the notch.
    for (const char *f : {"Geist-Regular", "Geist-Medium", "Geist-SemiBold", "Geist-Bold", "GeistMono-Regular", "GeistMono-Medium"})
        QFontDatabase::addApplicationFont(QStringLiteral(":/assets/fonts/%1.ttf").arg(QLatin1String(f)));
    {
        QFont font(QStringLiteral("Geist"));
        font.setPointSizeF(app.font().pointSizeF());
        app.setFont(font);
    }
    app.setApplicationDisplayName("linPixel");
    app.setApplicationVersion(kVersion);
    app.setOrganizationName("linpixel");
    app.setQuitOnLastWindowClosed(false);
    app.setWindowIcon(QIcon(":/assets/linpixel.svg"));
    // Icon themes that do not inherit Breeze still get every icon linPixel uses.
    QIcon::setFallbackThemeName(QStringLiteral("breeze"));
    // Quit cleanly on SIGTERM/SIGINT so the KWin watcher script is unloaded.
    std::signal(SIGTERM, [](int) { QMetaObject::invokeMethod(qApp, &QCoreApplication::quit, Qt::QueuedConnection); });
    std::signal(SIGINT, [](int) { QMetaObject::invokeMethod(qApp, &QCoreApplication::quit, Qt::QueuedConnection); });

    auto bus = QDBusConnection::sessionBus();
    if (args.contains("--wait-for-exit")) {
        QElapsedTimer t;
        t.start();
        while (bus.interface()->isServiceRegistered(kService) && t.elapsed() < 8000)
            QThread::msleep(100);
    }
    if (!bus.registerService(kService)) {
        // Already running: act like the toggle hotkey.
        return sendToRunning("Toggle", {QString()});
    }

    auto *config = new Config(&app);
    auto *shell = new Shell(&app);
    auto *stats = new SystemStats(&app);
    auto *media = new Media(&app);
    auto *clipboard = new ClipboardHistory(&app);
    auto *notifications = new Notifications(&app);
    auto *agents = new Agents(&app);
    auto *burnIt = new BurnIt(&app);
    auto *spectrum = new Spectrum(&app);
    auto *weather = new Weather(&app);
    auto *volume = new Volume(&app);
    auto *adMute = new AdMute(&app);
    auto *shelf = new FileShelf(&app);
    auto *controls = new SystemControls(&app);
    auto *bridge = new Bridge(shell, notifications, agents, &app);
    bus.registerObject("/Bridge", bridge, QDBusConnection::ExportScriptableSlots);
    QObject::connect(agents, &Agents::focusRequested, shell, &Shell::focusPids);

    QQmlApplicationEngine engine;
    engine.addImageProvider("clip", new ClipboardImageProvider(clipboard));
    qmlRegisterSingletonInstance("Linpixel", 1, 0, "Config", config);
    qmlRegisterSingletonInstance("Linpixel", 1, 0, "Shell", shell);
    qmlRegisterSingletonInstance("Linpixel", 1, 0, "Stats", stats);
    qmlRegisterSingletonInstance("Linpixel", 1, 0, "Media", media);
    qmlRegisterSingletonInstance("Linpixel", 1, 0, "Clipboard", clipboard);
    qmlRegisterSingletonInstance("Linpixel", 1, 0, "Notifications", notifications);
    qmlRegisterSingletonInstance("Linpixel", 1, 0, "Agents", agents);
    qmlRegisterSingletonInstance("Linpixel", 1, 0, "BurnIt", burnIt);
    qmlRegisterSingletonInstance("Linpixel", 1, 0, "Spectrum", spectrum);
    qmlRegisterSingletonInstance("Linpixel", 1, 0, "Weather", weather);
    qmlRegisterSingletonInstance("Linpixel", 1, 0, "Volume", volume);
    qmlRegisterSingletonInstance("Linpixel", 1, 0, "AdMute", adMute);
    qmlRegisterSingletonInstance("Linpixel", 1, 0, "Shelf", shelf);
    qmlRegisterSingletonInstance("Linpixel", 1, 0, "Controls", controls);
    auto *apps = new Apps(&app);
    qmlRegisterSingletonInstance("Linpixel", 1, 0, "Apps", apps);

    engine.load(QUrl("qrc:/qml/Main.qml"));
    if (engine.rootObjects().isEmpty())
        return 1;
    auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
    if (!window)
        return 1;
    shell->attach(window);
    QObject::connect(config, &Config::settingChanged, shell, [shell](const QString &k) {
        if (k == "screen")
            shell->applyScreen();
        else if (k == "autostart")
            shell->setAutostart(Config::instance()->value("autostart").toBool());
    });
    QObject::connect(&app, &QCoreApplication::aboutToQuit, shell, [shell] { shell->shutdown(); });
    const int rc = app.exec();
    // Tear down in reverse order so services can still read the config while saving.
    delete engine.rootObjects().value(0);
    for (QObject *o : QList<QObject *>{bridge, controls, shelf, adMute, volume, weather, agents, notifications, clipboard, media, stats, shell})
        delete o;
    delete config;
    return rc;
}
