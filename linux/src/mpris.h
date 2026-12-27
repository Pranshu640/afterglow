#pragma once
#include "core/track.h"
#include <QDBusConnection>
#include <QDBusMessage>
#include <QHash>
#include <QObject>
#include <QTimer>

struct Upcoming { QString title, artist; };

// Follows the players on this desktop over MPRIS, the standard that Spotify,
// VLC and the browsers speak, and passes commands back to the current one.
class Mpris : public QObject {
    Q_OBJECT
public:
    explicit Mpris(QObject* parent = nullptr);
    struct Source { QString service, owner, key, name, entry, trackId; Track track; quint64 played = 0; uint pid = 0; bool ready = false, hasList = false, coarse = false; };
    void start();
    void refresh();
    bool connected() const { return bus.isConnected(); }
    const Source* current() const { auto it = sources.constFind(now); return it == sources.constEnd() ? nullptr : &*it; }
    QVector<Source> all() const;
    void choose(const QString& service);           // empty goes back to automatic
    bool pinned() const { return !pin.isEmpty(); }
    void command(const QString& method);
    void seek(double seconds);
    void setShuffle(bool on);
    void setLoop(int mode);
    void raise();
    void poll();
    void queue(std::function<void(QVector<Upcoming>)> done);
signals:
    void changed(const Track& track);
    void sourcesChanged();
    void failed(const QString& what);
private slots:
    void owned(const QString& name, const QString& before, const QString& after);
    void properties(const QDBusMessage& message);
    void seeked(const QDBusMessage& message);
private:
    void add(const QString& service, const QString& owner);
    void remove(const QString& service);
    void apply(Source& s, const QVariantMap& values);
    void pick();
    void emitCurrent();
    void located(const QString& service, double position, double sent, double got);
    void set(const QString& name, const QVariant& value);
    QStringList servicesOf(const QString& owner) const;
    QDBusConnection bus;
    QHash<QString, Source> sources;
    QString now, pin;
    quint64 order = 0;
    QTimer timer, edge;
    // Some players only report whole seconds. Watch for the moment one ends.
    double lastReport = -1, edgeUntil = 0;
    int stuck = 0, since = 0;
};
