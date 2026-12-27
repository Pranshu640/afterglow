#pragma once
#include <QDBusConnection>
#include <QObject>
#include <QProcess>
#include <QQuickView>

// The windows: the player, and three helpers that float above other programs.
// Wayland doesn't let a normal window stay on top or place itself, so the
// helpers are programs of their own that draw through XWayland.
class App : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "io.github.pranshu640.afterglow")
    Q_PROPERTY(bool overlayShowing READ overlayShowing NOTIFY helpersChanged)
    Q_PROPERTY(bool compositing READ compositing CONSTANT)
    Q_PROPERTY(QString version READ version CONSTANT)
public:
    explicit App(QObject* parent = nullptr);
    void show(const QString& role);
    void close();
    bool overlayShowing() const { return overlay.state() != QProcess::NotRunning; }
    bool compositing() const;
    QString version() const { return AFTERGLOW_VERSION; }
    static constexpr const char* name = "io.github.pranshu640.afterglow";
public slots:
    Q_SCRIPTABLE void Show();
    Q_SCRIPTABLE void Mini();
    Q_SCRIPTABLE void Overlay();
    Q_SCRIPTABLE void Quit();
#ifdef AFTERGLOW_QA
    Q_SCRIPTABLE QString State();                  // what it believes, for tests
#endif
    void tellMain(const QString& method);           // from a helper
    void updateRim();
signals:
    void helpersChanged();
    void raised();
private:
    bool launch(QProcess& process, const QString& role);
    void stop(QProcess& process);
    void setupTray();
    QProcess mini, overlay, rim;
    QObject* window = nullptr;
    bool tray = false;
};
