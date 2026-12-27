#include "mpris.h"
#include <QDBusArgument>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusVariant>
#include <QDebug>
#include <functional>

static const QString prefix = "org.mpris.MediaPlayer2.", path = "/org/mpris/MediaPlayer2", iface = "org.mpris.MediaPlayer2.Player", props = "org.freedesktop.DBus.Properties";

static QVariant plain(const QVariant& v) {
    if (v.userType() == qMetaTypeId<QDBusVariant>()) return plain(v.value<QDBusVariant>().variant());
    if (v.userType() == qMetaTypeId<QDBusObjectPath>()) return v.value<QDBusObjectPath>().path();
    return v;
}
static QVariantMap map(const QVariant& v) {
    const QVariant p = plain(v);
    if (p.userType() == qMetaTypeId<QDBusArgument>()) return qdbus_cast<QVariantMap>(p.value<QDBusArgument>());
    return p.toMap();
}
static QString words(const QVariant& v) {
    const QVariant p = plain(v);
    if (p.userType() == qMetaTypeId<QDBusArgument>()) return qdbus_cast<QStringList>(p.value<QDBusArgument>()).join(", ").trimmed();
    if (p.typeId() == QMetaType::QStringList) return p.toStringList().join(", ").trimmed();
    return p.toString().trimmed();
}
static void later(QObject* owner, const QDBusPendingCall& call, std::function<void(const QDBusMessage&)> done) {
    auto* w = new QDBusPendingCallWatcher(call, owner);
    QObject::connect(w, &QDBusPendingCallWatcher::finished, owner, [done = std::move(done)](QDBusPendingCallWatcher* w) { w->deleteLater(); done(w->reply()); });
}

Mpris::Mpris(QObject* parent) : QObject(parent), bus(QDBusConnection::sessionBus()) {
    timer.setInterval(1000);
    connect(&timer, &QTimer::timeout, this, &Mpris::poll);
    edge.setInterval(40);
    connect(&edge, &QTimer::timeout, this, &Mpris::poll);
}
void Mpris::start() {
    if (!bus.isConnected()) return;
    bus.connect("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "NameOwnerChanged", this, SLOT(owned(QString, QString, QString)));
    bus.connect(QString(), path, props, "PropertiesChanged", this, SLOT(properties(QDBusMessage)));
    bus.connect(QString(), path, iface, "Seeked", this, SLOT(seeked(QDBusMessage)));
    refresh();
}
void Mpris::refresh() {
    auto ask = QDBusMessage::createMethodCall("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "ListNames");
    later(this, bus.asyncCall(ask), [this](const QDBusMessage& r) {
        for (const QString& name : r.arguments().value(0).toStringList()) {
            if (!name.startsWith(prefix)) continue;
            auto who = QDBusMessage::createMethodCall("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "GetNameOwner");
            who << name;
            later(this, bus.asyncCall(who), [this, name](const QDBusMessage& r) { if (r.type() == QDBusMessage::ReplyMessage) add(name, r.arguments().value(0).toString()); });
        }
    });
}
void Mpris::owned(const QString& name, const QString&, const QString& after) {
    if (!name.startsWith(prefix)) return;
    if (after.isEmpty()) remove(name); else add(name, after);
}
QStringList Mpris::servicesOf(const QString& owner) const {
    QStringList out;
    for (const Source& s : sources) if (s.owner == owner || s.service == owner) out.append(s.service);
    return out;
}
void Mpris::add(const QString& service, const QString& owner) {
    // playerctld repeats another player, so it would show everything twice.
    if (service == prefix + "playerctld") return;
    Source& s = sources[service];
    s.service = service;
    s.owner = owner;
    s.key = service.mid(prefix.size()).section('.', 0, 0).toLower();
    if (s.name.isEmpty()) s.name = s.key.isEmpty() ? "Media" : s.key.left(1).toUpper() + s.key.mid(1);
    s.track.player = s.key;
    auto who = QDBusMessage::createMethodCall("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "GetConnectionUnixProcessID");
    who << owner;
    later(this, bus.asyncCall(who), [this, service](const QDBusMessage& r) { if (r.type() == QDBusMessage::ReplyMessage && sources.contains(service)) sources[service].pid = r.arguments().value(0).toUInt(); });
    auto about = QDBusMessage::createMethodCall(service, path, props, "GetAll");
    about << QString("org.mpris.MediaPlayer2");
    later(this, bus.asyncCall(about), [this, service](const QDBusMessage& r) {
        if (!sources.contains(service)) return;
        const auto v = map(r.arguments().value(0));
        Source& s = sources[service];
        if (!v.value("Identity").toString().isEmpty()) s.name = v.value("Identity").toString();
        s.entry = v.value("DesktopEntry").toString();
        s.track.canRaise = v.value("CanRaise").toBool();
        s.hasList = v.value("HasTrackList").toBool();
        if (service == now) emitCurrent();
        emit sourcesChanged();
    });
    auto all = QDBusMessage::createMethodCall(service, path, props, "GetAll");
    all << iface;
    later(this, bus.asyncCall(all), [this, service](const QDBusMessage& r) {
        if (!sources.contains(service) || r.type() != QDBusMessage::ReplyMessage) return;
        Source& s = sources[service];
        s.ready = true;
        apply(s, map(r.arguments().value(0)));
        pick();
        emit sourcesChanged();
    });
}
void Mpris::remove(const QString& service) {
    if (!sources.remove(service)) return;
    if (pin == service) pin.clear();
    if (now == service) now.clear();
    pick();
    emit sourcesChanged();
}
void Mpris::apply(Source& s, const QVariantMap& v) {
    Track& t = s.track;
    const double here = wallClock();
    // Moving the clock forward first keeps the place when only the rate or state changes.
    t.elapsed = t.position(here);
    t.stamp = here;
    if (v.contains("Metadata")) {
        const auto m = map(v["Metadata"]);
        const QString before = t.id(), beforeId = s.trackId;
        s.trackId = words(m.value("mpris:trackid"));
        t.title = words(m.value("xesam:title"));
        t.artist = words(m.value("xesam:artist"));
        if (t.artist.isEmpty()) t.artist = words(m.value("xesam:albumArtist"));
        t.album = words(m.value("xesam:album"));
        t.art = words(m.value("mpris:artUrl"));
        if (t.title.isEmpty()) {
            // A plain file or stream only has an address.
            const QUrl url(words(m.value("xesam:url")));
            t.title = QUrl::fromPercentEncoding(url.fileName().toUtf8()).section('.', 0, -2);
        }
        t.duration = std::max(0.0, plain(m.value("mpris:length")).toDouble() / 1e6);
        if (t.duration > 31536000) t.duration = 0;
        const double bpm = plain(m.value("xesam:audioBPM")).toDouble();
        t.bpm = bpm >= 45 && bpm <= 220 ? std::optional(bpm) : std::nullopt;
        if (t.id() != before || (s.trackId != beforeId && !beforeId.isEmpty())) t.elapsed = 0;
    }
    if (v.contains("PlaybackStatus")) {
        const bool playing = v["PlaybackStatus"].toString() == "Playing";
        if (playing && !t.playing) s.played = ++order;
        t.playing = playing;
        if (v["PlaybackStatus"].toString() == "Stopped") t.elapsed = 0;
    }
    if (v.contains("Rate")) t.rate = v["Rate"].toDouble();
    if (t.rate <= 0) t.rate = 1;
    if (v.contains("Position")) t.elapsed = v["Position"].toDouble() / 1e6;
    auto flag = [&](const char* name, bool& to) { if (v.contains(name)) to = v[name].toBool(); };
    flag("CanGoNext", t.canNext);
    flag("CanGoPrevious", t.canPrevious);
    flag("CanPlay", t.canPlay);
    flag("CanPause", t.canPause);
    flag("CanSeek", t.canSeek);
    if (v.contains("Shuffle")) t.shuffle = v["Shuffle"].toBool();
    if (v.contains("LoopStatus")) { const QString l = v["LoopStatus"].toString(); t.loop = l == "Track" ? 1 : l == "Playlist" ? 2 : 0; }
}
void Mpris::properties(const QDBusMessage& message) {
    if (message.arguments().value(0).toString() != iface) return;
    const auto values = map(message.arguments().value(1));
    for (const QString& service : servicesOf(message.service())) {
        Source& s = sources[service];
        apply(s, values);
        const bool was = service == now;
        pick();
        if (service == now && was) emitCurrent();
        // The place isn't part of these messages, so ask for it.
        if (service == now && (values.contains("Metadata") || values.contains("PlaybackStatus") || values.contains("Rate"))) {
            lastReport = -1;
            stuck = 0;
            if (s.coarse) since = 100;
            poll();
        }
    }
    emit sourcesChanged();
}
void Mpris::seeked(const QDBusMessage& message) {
    for (const QString& service : servicesOf(message.service())) {
        Source& s = sources[service];
        s.track.elapsed = message.arguments().value(0).toLongLong() / 1e6;
        s.track.stamp = wallClock();
        if (service == now) { lastReport = -1; stuck = 0; emitCurrent(); }
    }
}
// The player that started last leads. A paused one keeps its place until
// something else plays.
void Mpris::pick() {
    static const QStringList browsers{"chromium", "chrome", "firefox", "brave", "edge", "vivaldi", "opera", "zen", "librewolf"};
    QString best = pin;
    if (best.isEmpty() || !sources.contains(best)) {
        best.clear();
        auto rank = [&](const Source& s) {
            if (!s.ready || (s.track.title.isEmpty() && !s.track.playing)) return quint64(0);
            // Plasma's browser add-on repeats what the browser says, with more detail.
            if (browsers.contains(s.key)) for (const Source& o : sources) if (o.key == "plasma-browser-integration" && o.track.title == s.track.title) return quint64(0);
            return (s.track.playing ? quint64(1) << 40 : 0) + (s.service == now ? quint64(1) << 20 : 0) * (s.track.playing ? 0 : 1) + s.played + 1;
        };
        quint64 high = 0;
        for (const Source& s : sources) { const quint64 r = rank(s); if (r > high) { high = r; best = s.service; } }
    }
    if (best == now && !best.isEmpty()) return;
    now = best;
    lastReport = -1;
    stuck = since = 0;
    edge.stop();
    emitCurrent();
    if (!now.isEmpty()) poll();
}
void Mpris::emitCurrent() {
    const Source* s = current();
    emit changed(s ? s->track : Track());
    if (s && s->track.playing) { if (!timer.isActive()) timer.start(); }
    else { timer.stop(); edge.stop(); }
}
void Mpris::poll() {
    if (now.isEmpty()) return;
    const QString service = now;
    auto ask = QDBusMessage::createMethodCall(service, path, props, "Get");
    ask << iface << QString("Position");
    const double sent = wallClock();
    later(this, bus.asyncCall(ask), [this, service, sent](const QDBusMessage& r) {
        if (r.type() == QDBusMessage::ReplyMessage) located(service, plain(r.arguments().value(0)).toDouble() / 1e6, sent, wallClock());
    });
}
void Mpris::located(const QString& service, double position, double sent, double got) {
    if (service != now) return;
    Source& s = sources[service];
    // A slow answer says little about where the song is now.
    if (got - sent > 0.25) return;
    const double at = (sent + got) / 2;
    if (!s.track.playing) {
        lastReport = -1;
        if (std::abs(s.track.elapsed - position) > 0.01) { s.track.elapsed = position; s.track.stamp = at; emitCurrent(); }
        return;
    }
    const bool same = position == lastReport, rounded = std::abs(position - std::round(position)) < 1e-6;
    if (edge.isActive()) {
        if (!rounded) { edge.stop(); s.coarse = false; }
        else if (!same && lastReport >= 0) {
            // The second just turned over, so this one is exact.
            edge.stop();
            s.coarse = true;
            since = 0;
            s.track.elapsed = position;
            s.track.stamp = at;
            lastReport = position;
            s.track.sure = true;
            emitCurrent();
            s.track.sure = false;
            return;
        } else {
            lastReport = position;
            if (got > edgeUntil) edge.stop();
            return;
        }
    }
    if (rounded && (position > 0 || s.coarse)) {
        // Only whole seconds. The middle of that second is the best guess until the next one starts.
        const double off = position + 0.5 - s.track.position(at);
        const bool lost = std::abs(off) > 0.62;
        if (lost) { s.track.elapsed = position + 0.5; s.track.stamp = at; emitCurrent(); }
        if (lost || !s.coarse || ++since > 20) { lastReport = position; edgeUntil = got + 1.3; edge.start(); }
        return;
    }
    // A player that never moves its position leaves the clock to us.
    if (same) { if (++stuck >= 2) return; } else stuck = 0;
    lastReport = position;
    s.track.elapsed = position;
    s.track.stamp = at;
    emitCurrent();
}
QVector<Mpris::Source> Mpris::all() const {
    QVector<Source> out;
    for (const Source& s : sources) if (s.ready) out.append(s);
    std::sort(out.begin(), out.end(), [](const Source& a, const Source& b) { return a.name.compare(b.name, Qt::CaseInsensitive) < 0; });
    return out;
}
void Mpris::choose(const QString& service) { pin = service; pick(); emit sourcesChanged(); }
void Mpris::command(const QString& method) {
    if (now.isEmpty()) return;
    later(this, bus.asyncCall(QDBusMessage::createMethodCall(now, path, iface, method)), [this](const QDBusMessage& r) {
        if (r.type() == QDBusMessage::ErrorMessage) emit failed("Control unavailable in this player");
    });
}
void Mpris::seek(double to) {
    if (now.isEmpty()) return;
    Source& s = sources[now];
    const double from = s.track.position();
    QDBusMessage m;
    if (s.trackId.startsWith('/') && !s.trackId.endsWith("/NoTrack")) {
        m = QDBusMessage::createMethodCall(now, path, iface, "SetPosition");
        m << QVariant::fromValue(QDBusObjectPath(s.trackId)) << qlonglong(to * 1e6);
    } else {
        m = QDBusMessage::createMethodCall(now, path, iface, "Seek");
        m << qlonglong((to - from) * 1e6);
    }
    s.track.elapsed = to;
    s.track.stamp = wallClock();
    lastReport = -1;
    later(this, bus.asyncCall(m), [this](const QDBusMessage& r) { if (r.type() == QDBusMessage::ErrorMessage) { emit failed("The source didn’t accept the seek"); poll(); } });
}
void Mpris::set(const QString& name, const QVariant& value) {
    if (now.isEmpty()) return;
    auto m = QDBusMessage::createMethodCall(now, path, props, "Set");
    m << iface << name << QVariant::fromValue(QDBusVariant(value));
    later(this, bus.asyncCall(m), [this](const QDBusMessage& r) { if (r.type() == QDBusMessage::ErrorMessage) emit failed("Control unavailable in this player"); });
}
void Mpris::setShuffle(bool on) { set("Shuffle", on); }
void Mpris::setLoop(int mode) { set("LoopStatus", mode == 1 ? "Track" : mode == 2 ? "Playlist" : "None"); }
void Mpris::raise() { if (!now.isEmpty()) bus.asyncCall(QDBusMessage::createMethodCall(now, path, "org.mpris.MediaPlayer2", "Raise")); }
void Mpris::queue(std::function<void(QVector<Upcoming>)> done) {
    const Source* s = current();
    if (!s || !s->hasList) { done({}); return; }
    const QString service = now, list = "org.mpris.MediaPlayer2.TrackList", here = s->trackId;
    auto ask = QDBusMessage::createMethodCall(service, path, props, "Get");
    ask << list << QString("Tracks");
    later(this, bus.asyncCall(ask), [this, service, list, here, done](const QDBusMessage& r) {
        const QVariant v = plain(r.arguments().value(0));
        QList<QDBusObjectPath> ids;
        if (v.userType() == qMetaTypeId<QDBusArgument>()) ids = qdbus_cast<QList<QDBusObjectPath>>(v.value<QDBusArgument>()); else ids = v.value<QList<QDBusObjectPath>>();
        int at = -1;
        for (int i = 0; i < ids.size(); ++i) if (ids[i].path() == here) at = i;
        if (at < 0) { done({}); return; }
        ids = ids.mid(at + 1, 30);
        if (ids.isEmpty()) { done({}); return; }
        auto more = QDBusMessage::createMethodCall(service, path, list, "GetTracksMetadata");
        more << QVariant::fromValue(ids);
        later(this, bus.asyncCall(more), [done](const QDBusMessage& r) {
            QVector<Upcoming> out;
            const QVariant v = r.arguments().value(0);
            if (v.userType() == qMetaTypeId<QDBusArgument>()) {
                const auto a = v.value<QDBusArgument>();
                a.beginArray();
                while (!a.atEnd()) { QVariantMap m; a >> m; out.append({words(m.value("xesam:title")), words(m.value("xesam:artist"))}); }
                a.endArray();
            }
            done(out);
        });
    });
}
