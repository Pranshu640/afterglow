#include "app.h"
#include "player.h"
#include "ui/flow.h"
#include "ui/scenery.h"
#include "ui/stage.h"
#include <QAction>
#include <QApplication>
#include <QCommandLineParser>
#include <QDBusInterface>
#include <QFile>
#include <QMenu>
#include <QPainter>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickImageProvider>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QSvgRenderer>
#include <QSystemTrayIcon>
#include <csignal>
#ifdef HAVE_XCB
#include <xcb/xcb.h>
#endif
#ifdef AFTERGLOW_QA
#include "../tests/record.h"
#endif

class Icons : public QQuickImageProvider {
public:
    Icons() : QQuickImageProvider(Image) {}
    QImage requestImage(const QString& id, QSize* size, const QSize& want) override {
        const QString name = id.section('/', 0, 0), color = id.section('/', 1);
        QFile f(":/assets/icons/" + name + ".svg");
        const QSize s = want.isValid() ? want : QSize(32, 32);
        QImage image(s, QImage::Format_ARGB32_Premultiplied);
        image.fill(Qt::transparent);
        if (f.open(QIODevice::ReadOnly)) {
            QSvgRenderer svg(f.readAll().replace("currentColor", color.isEmpty() ? QByteArray("#ffffff") : "#" + color.toLatin1()));
            QPainter p(&image);
            p.setRenderHint(QPainter::Antialiasing);
            svg.render(&p);
        }
        if (size) *size = s;
        return image;
    }
};

static bool wayland() { return QGuiApplication::platformName().startsWith("wayland"); }

App::App(QObject* parent) : QObject(parent) {
    for (QProcess* p : {&mini, &overlay, &rim}) {
        p->setProcessChannelMode(QProcess::ForwardedChannels);
        connect(p, &QProcess::stateChanged, this, &App::helpersChanged);
    }
    connect(&overlay, &QProcess::finished, this, [this](int code) { if (code) { Show(); Player::get()->message("The overlay couldn’t start on this desktop"); } });
    connect(&mini, &QProcess::finished, this, [this] { if (!window->property("visible").toBool() && !overlayShowing() && !tray) QCoreApplication::quit(); });
    connect(qApp, &QCoreApplication::aboutToQuit, this, [this] { for (QProcess* p : {&mini, &overlay, &rim}) stop(*p); });
}
bool App::compositing() const {
    if (wayland() || !qEnvironmentVariableIsEmpty("WAYLAND_DISPLAY")) return true;
#ifdef HAVE_XCB
    // Without a compositor a transparent window is a black one.
    if (auto* x = qGuiApp->nativeInterface<QNativeInterface::QX11Application>()) {
        xcb_connection_t* c = x->connection();
        auto* atom = xcb_intern_atom_reply(c, xcb_intern_atom(c, 0, 13, "_NET_WM_CM_S0"), nullptr);
        if (!atom) return false;
        auto* owner = xcb_get_selection_owner_reply(c, xcb_get_selection_owner(c, atom->atom), nullptr);
        const bool on = owner && owner->owner != XCB_NONE;
        free(atom);
        free(owner);
        return on;
    }
#endif
    return true;
}
bool App::launch(QProcess& p, const QString& role) {
    if (p.state() != QProcess::NotRunning) return true;
    auto env = QProcessEnvironment::systemEnvironment();
    if (wayland()) {
        if (env.value("DISPLAY").isEmpty()) { Player::get()->message("This needs XWayland, which isn’t running"); return false; }
        env.insert("QT_QPA_PLATFORM", "xcb");
    }
    // An AppImage can only be started again through its own file.
    p.setProcessEnvironment(env);
    p.start(QCoreApplication::applicationFilePath(), {"--" + role});
    return p.waitForStarted(3000);
}
void App::stop(QProcess& p) {
    if (p.state() == QProcess::NotRunning) return;
    p.blockSignals(true);
    p.terminate();
    if (!p.waitForFinished(800)) { p.kill(); p.waitForFinished(300); }
    p.blockSignals(false);
    emit helpersChanged();
}
void App::Show() {
    if (!window) return;
    stop(overlay);
    stop(mini);
    window->setProperty("visible", true);
    if (auto* w = qobject_cast<QQuickWindow*>(window)) { w->raise(); w->requestActivate(); }
}
void App::Mini() {
    stop(overlay);
    if (launch(mini, "mini")) window->setProperty("visible", false);
}
void App::Overlay() {
    if (overlayShowing()) { Show(); return; }
    if (!compositing()) { Player::get()->message("The overlay needs a desktop with compositing"); return; }
    if (!Player::get()->hasLines()) return;
    stop(mini);
    if (launch(overlay, "overlay")) { window->setProperty("visible", false); Player::get()->openSource(); }
}
void App::close() { delete findChild<QQmlApplicationEngine*>(); window = nullptr; }
void App::Quit() { QCoreApplication::quit(); }
void App::updateRim() {
    auto* p = Player::get();
    const bool want = p->mood->desktop() && p->playing() && compositing();
    if (want) launch(rim, "rim"); else stop(rim);
}
void App::tellMain(const QString& method) {
    QDBusInterface(name, "/", name).asyncCall(method);
    if (method == "Show") QCoreApplication::quit();
}
void App::setupTray() {
    if (!QSystemTrayIcon::isSystemTrayAvailable()) return;
    auto* icon = new QSystemTrayIcon(QIcon(":/assets/afterglow.png"), this);
    auto* menu = new QMenu;
    connect(menu, &QMenu::aboutToShow, menu, [this, menu] {
        auto* p = Player::get();
        menu->clear();
        if (p->present()) {
            menu->addAction(p->title().left(40))->setEnabled(false);
            menu->addAction(p->playing() ? "Pause" : "Play", p, &Player::playPause);
            menu->addSeparator();
        }
        if (overlayShowing()) menu->addAction("Stop Video Lyrics", this, &App::Show);
        menu->addAction("Show Afterglow", this, &App::Show);
        menu->addAction("Float Player", this, &App::Mini);
        QAction* glow = menu->addAction("Glow Around Main Display");
        glow->setCheckable(true);
        glow->setChecked(p->mood->desktop());
        connect(glow, &QAction::toggled, p->mood, &Mood::set_desktop);
        menu->addSeparator();
        menu->addAction("Quit Afterglow", this, &App::Quit);
    });
    menu->addAction("Show Afterglow", this, &App::Show);
    icon->setContextMenu(menu);
    icon->setToolTip("Afterglow");
    connect(icon, &QSystemTrayIcon::activated, this, [this](QSystemTrayIcon::ActivationReason r) { if (r == QSystemTrayIcon::Trigger) Show(); });
    icon->show();
    tray = true;
}
void App::show(const QString& role) {
    auto* p = Player::get();
    auto* engine = new QQmlApplicationEngine(this);
    engine->addImageProvider("icon", new Icons);
    auto* c = engine->rootContext();
    c->setContextProperty("app", this);
    c->setContextProperty("player", p);
    c->setContextProperty("mood", p->mood);
    c->setContextProperty("rhythm", p->rhythm);
    c->setContextProperty("sound", p->sound());
    engine->load(QUrl("qrc:/qml/" + QString(role == "main" ? "Main" : role == "mini" ? "Mini" : role == "overlay" ? "Overlay" : "Rim") + ".qml"));
    if (engine->rootObjects().isEmpty()) ::exit(1);
    window = engine->rootObjects().first();
    if (role != "main") return;
    setupTray();
    connect(p, &Player::trackChanged, this, &App::updateRim);
    connect(p->mood, &Mood::changed, this, &App::updateRim);
}

#ifdef AFTERGLOW_QA
QString App::State() {
    auto* p = Player::get();
    const int i = p->score.cursor(p->track.position() + p->delay());
    return QString("{\"at\":%1,\"position\":%2,\"playing\":%3,\"title\":\"%4\",\"source\":\"%5\",\"lyrics\":\"%6\",\"word\":%7,\"bpm\":%8,\"tempo\":\"%9\",\"volume\":%10,\"matched\":%11,\"follow\":\"%12\"}")
        .arg(wallClock(), 0, 'f', 4).arg(p->track.position(), 0, 'f', 4).arg(p->playing() ? "true" : "false", p->track.title, p->source(), p->lyrics())
        .arg(i).arg(p->rhythm->bpm()).arg(p->rhythm->origin()).arg(p->sound()->volume()).arg(p->matched() ? "true" : "false", p->followStatus());
}
#endif

int main(int argc, char** argv) {
    QCoreApplication::setApplicationName("afterglow");
    QCoreApplication::setApplicationVersion(AFTERGLOW_VERSION);
    QGuiApplication::setApplicationDisplayName("Afterglow");
    QGuiApplication::setDesktopFileName(App::name);
    // Asking for the version shouldn't need a display.
    if (argc == 2 && (!qstrcmp(argv[1], "--version") || !qstrcmp(argv[1], "-v"))) { puts("Afterglow " AFTERGLOW_VERSION); return 0; }
    QQuickWindow::setDefaultAlphaBuffer(true);
    QApplication application(argc, argv);
    application.setQuitOnLastWindowClosed(false);
    application.setWindowIcon(QIcon(":/assets/afterglow.png"));

    QCommandLineParser args;
    args.setApplicationDescription("Lyrics, light and the cover for whatever you already have on.");
    args.addHelpOption();
    args.addVersionOption();
    const QCommandLineOption lyrics("lyrics", "Open on the lyrics."), mini("mini", "The floating player."), overlay("overlay", "Lyrics over the video."), rim("rim", "Light around the display.");
    QCommandLineOption hidden[] = {mini, overlay, rim};
    args.addOption(lyrics);
    for (auto& o : hidden) { o.setFlags(QCommandLineOption::HiddenFromHelp); args.addOption(o); }
#ifdef AFTERGLOW_QA
    Record::options(args);
#endif
    args.process(application);
    const QString role = args.isSet(mini) ? "mini" : args.isSet(overlay) ? "overlay" : args.isSet(rim) ? "rim" : "main";

    App app;
    auto bus = QDBusConnection::sessionBus();
    if (role == "main" && bus.isConnected()) {
        // Starting Afterglow again brings back the window that is already there.
        if (!bus.registerService(App::name)) { QDBusInterface(App::name, "/", App::name).call("Show"); return 0; }
        bus.registerObject("/", &app, QDBusConnection::ExportScriptableSlots);
    }
    for (int s : {SIGTERM, SIGINT}) std::signal(s, [](int) { QCoreApplication::quit(); });
    // Quitting from a signal needs the event loop to turn once more.
    QTimer pulse;
    pulse.start(400);

    QQuickStyle::setStyle("Basic");
    loadFonts();
    application.setFont([] { QFont f("Inter"); f.setPixelSize(14); return f; }());
    qmlRegisterType<LyricStage>("Afterglow", 1, 0, "LyricStage");
    qmlRegisterType<FlowView>("Afterglow", 1, 0, "FlowView");
    qmlRegisterType<Halo>("Afterglow", 1, 0, "Halo");
    qmlRegisterType<ArtField>("Afterglow", 1, 0, "ArtField");
    qmlRegisterType<Sleeve>("Afterglow", 1, 0, "Sleeve");
    Player player;
    if (args.isSet(lyrics)) player.setPage("lyrics");
#ifdef AFTERGLOW_QA
    if (Record::run(args, app, player)) { const int code = application.exec(); app.close(); return code; }
#endif
    app.show(role);
    player.start();
    const int code = application.exec();
    app.close();
    return code;
}
