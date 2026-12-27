#include "player.h"
#include "follower.h"
#include <QClipboard>
#include <QCryptographicHash>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QProcess>
#include <QStandardPaths>

Player::Player(QObject* parent)
    : QObject(parent), store(QSettings::IniFormat, QSettings::UserScope, "afterglow", "afterglow"), m_sound(new Sound(this)),
      mood(new Mood(&store, this)), rhythm(new Rhythm(m_sound, this)), timing(&store), follower(new Follower(m_sound, &store, this)) {
    self = this;
    m_style = store.value("lyrics/style", "Bloom").toString();
    if (!styles().contains(m_style)) m_style = "Bloom";
    m_saved = store.value("favorites").toStringList();
    online = store.value("lyrics/online").toStringList();
    hd = store.value("cover/catalog", true).toBool();
    toastTimer.setSingleShot(true);
    toastTimer.setInterval(2200);
    connect(&toastTimer, &QTimer::timeout, this, [this] { m_toast.clear(); emit toastChanged(); });
    gone.setSingleShot(true);
    gone.setInterval(900);
    connect(&gone, &QTimer::timeout, this, [this] { accept({}); });
    connect(&mpris, &Mpris::changed, this, [this](const Track& t) {
        // Browsers drop a session for a moment between songs.
        if (!t.present()) { if (!gone.isActive()) gone.start(); return; }
        gone.stop();
        accept(t);
    });
    connect(&mpris, &Mpris::sourcesChanged, this, &Player::sourcesChanged);
    connect(&mpris, &Mpris::failed, this, &Player::message);
    retiming.setInterval(50);
    connect(&retiming, &QTimer::timeout, this, [this] {
        if (better.size() != lines.size()) { retiming.stop(); return; }
        const bool force = ++betterTries >= 40;
        if (betterFirst && !timing.heard) timing.select(track, true);
        const double here = track.playing ? track.position() + delay() + lead : -1;
        if (const auto chosen = Score::swap(lines, better, track.duration, here, force)) { retiming.stop(); setLines(*chosen); emit lyricsChanged(); }
    });
    connect(follower, &Follower::found, this, [this](const Lines& l, bool first) { better = l; betterFirst = first; betterTries = 0; retiming.start(); });
    connect(follower, &Follower::changed, this, &Player::followChanged);
}
void Player::start() {
    m_sound->start();
    mpris.start();
    // The mini player, the overlay and the main window each run on their own
    // and share what they know through the settings file.
    store.sync();
    if (!QFile::exists(store.fileName())) { store.setValue("version", AFTERGLOW_VERSION); store.sync(); }
    watcher.addPath(store.fileName());
    connect(&watcher, &QFileSystemWatcher::fileChanged, this, [this] {
        QTimer::singleShot(60, this, [this] {
            watcher.addPath(store.fileName());
            mood->reload();
            const int before = timing.steps;
            timing.select(track, timing.heard);
            m_saved = store.value("favorites").toStringList();
            emit savedChanged();
            const QStringList now = store.value("lyrics/online").toStringList();
            const bool was = granted();
            online = now;
            if (was != granted()) loadLyrics();
            else if (before != timing.steps) emit lyricsChanged();
        });
    });
}
QVariantList Player::sources() const {
    QVariantList out;
    auto* here = mpris.current();
    for (const auto& s : mpris.all()) out.append(QVariantMap{{"id", s.service}, {"name", s.name}, {"title", s.track.title}, {"playing", s.track.playing}, {"current", here && here->service == s.service}});
    return out;
}

// MARK: Track

void Player::accept(const Track& incoming) {
    Track fresh = incoming;
    const bool changed = fresh.id() != track.id(), album = fresh.album != track.album || (track.duration == 0 && fresh.duration > 0);
    const double here = wallClock();
    if (!changed && here - lastSeek < 0.65 && std::abs(fresh.position(here) - track.position(here)) > 2) { fresh.elapsed = track.position(here); fresh.stamp = here; }
    // Players report the position again and again, a few hundredths of a second
    // apart. Ease into those so the lyrics don't twitch, and follow real jumps.
    const double gap = fresh.position(here) - track.position(here);
    const bool same = !changed && fresh.playing && track.playing && fresh.rate == track.rate;
    if (same && !fresh.sure && std::abs(gap) < 0.35) { fresh.elapsed = track.position(here) + gap * 0.2; fresh.stamp = here; }
    const bool jumped = changed || !same || std::abs(gap) >= 0.35;
    auto visible = [](const Track& t) { return std::tuple(t.id(), t.album, t.art, t.playing, t.duration, t.canNext, t.canPrevious, t.canSeek, t.canPause, t.canRaise, t.shuffle, t.loop); };
    const bool shown = visible(fresh) != visible(track);
    const bool art = changed || album || fresh.art != track.art;
    rhythm->match(fresh);
    const bool length = fresh.duration != track.duration;
    track = fresh;
    if (!changed) follower->clock(track, jumped);
    if (art) updateArt(changed || album);
    if (changed) {
        timing.select(track);
        m_toast.clear();
        emit toastChanged();
        lastSeek = 0;
        m_upcoming.clear();
        emit queueChanged();
        emit savedChanged();
        loadLyrics();
        if (m_page == "queue") loadQueue();
    } else if (length && !lines.isEmpty()) setLines(lines);
    if (shown) emit trackChanged();
    emit moved();
}
void Player::playPause() {
    if (!track.present()) return;
    mpris.command(track.canPause || !track.playing ? "PlayPause" : "Stop");
}
void Player::seek(double t) {
    if (!seekable()) return;
    lastSeek = wallClock();
    track.elapsed = std::clamp(t, 0.0, track.duration);
    track.stamp = lastSeek;
    follower->clock(track, true);
    mpris.seek(track.elapsed);
    emit moved();
    const double stamp = lastSeek;
    QTimer::singleShot(900, this, [this, stamp] { if (stamp == lastSeek) mpris.poll(); });
}
void Player::openSource() {
    if (track.canRaise) mpris.raise();
}
void Player::setPage(const QString& p) {
    if (p == m_page) return;
    m_page = p;
    emit pageChanged();
    if (p == "queue") loadQueue();
}
void Player::setStyle(const QString& s) {
    if (s == m_style || !styles().contains(s)) return;
    m_style = s;
    store.setValue("lyrics/style", s);
    emit styleChanged();
}
void Player::loadQueue() {
    const quint64 mine = ++queueRound;
    fetching = true;
    emit queueChanged();
    mpris.queue([this, mine](const QVector<Upcoming>& items) {
        if (mine != queueRound) return;
        fetching = false;
        m_upcoming.clear();
        for (const auto& i : items) m_upcoming.append(QVariantMap{{"title", i.title}, {"artist", i.artist}});
        emit queueChanged();
    });
}
void Player::message(const QString& text) { m_toast = text; emit toastChanged(); toastTimer.start(); }
void Player::star() {
    if (!present()) return;
    if (isSaved()) { m_saved.removeAll(track.id()); message("Removed from favorites"); }
    else { m_saved.prepend(track.id()); message("Saved in Afterglow"); }
    store.setValue("favorites", m_saved);
    emit savedChanged();
}
void Player::unstar(const QString& id) { m_saved.removeAll(id); store.setValue("favorites", m_saved); emit savedChanged(); }
void Player::copy(const QString& text) { QGuiApplication::clipboard()->setText(text); }
void Player::toggleLive() {
    auto* s = mpris.current();
    if (rhythm->live()) rhythm->setLive(false, 0, {});
    else if (s) rhythm->setLive(true, s->pid, {s->key, s->name, s->entry});
}

// MARK: Lyrics

double Player::delay() const { return timing.seconds() - (follower->locked() ? m_sound->latency() : 0); }
void Player::setLines(const Lines& fresh) {
    QStringList a, b;
    for (const Line& l : fresh) a.append(l.text);
    for (const Line& l : lines) b.append(l.text);
    lines = fresh;
    score = Score(lines, track.duration);
    ++timingVersion;
    if (a != b) ++scoreVersion;
}
// Everything on screen starts from here, with a time on each word.
void Player::show(const Lines& fresh) {
    retiming.stop();
    auto* s = mpris.current();
    setLines(follower->load(fresh, track, s ? s->pid : 0, s ? QStringList{s->key, s->name, s->entry} : QStringList()));
    if (follower->locked() != timing.heard) timing.select(track, follower->locked());
}
void Player::use(const Song& song) {
    show(song.timed.isEmpty() ? Line::parse(song.synced) : song.timed);
    m_plain = song.plain;
    if (lines.isEmpty() && m_plain.isEmpty()) { state = song.instrumental ? "instrumental" : "error"; reason = "No lyrics found"; }
    else state = "ready";
    emit lyricsChanged();
}
void Player::loadLyrics() {
    library.cancel();
    show({});
    m_plain.clear();
    reason.clear();
    state = "off";
    const Track item = track;
    if (!local.contains(item.id())) {
        // A file opened in the main window is there for the mini player too, until you log out.
        QFile f(localFile());
        if (item.present() && f.open(QIODevice::ReadOnly)) local[item.id()] = Line::parse(QString::fromUtf8(f.readAll()));
    }
    if (local.contains(item.id())) { show(local[item.id()]); state = "ready"; emit lyricsChanged(); return; }
    if (!granted() || !item.present() || item.title.isEmpty()) { emit lyricsChanged(); return; }
    state = "loading";
    emit lyricsChanged();
    library.lyrics(item, [this, id = item.id()](Library::Result result, const Song& song) {
        if (id != track.id()) return;
        if (result == Library::Found) { use(song); return; }
        state = "error";
        reason = result == Library::Offline ? "Couldn’t reach LRCLIB" : "No matching lyrics";
        emit lyricsChanged();
    });
}
void Player::toggleLyrics() {
    if (!present()) return;
    if (granted()) online.removeAll(track.player); else online.append(track.player);
    store.setValue("lyrics/online", online);
    setPage(granted() || imported() ? "lyrics" : "artwork");
    loadLyrics();
}
QString Player::localFile() const {
    const QString base = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    return (base.isEmpty() ? QDir::tempPath() : base) + "/afterglow-" + QCryptographicHash::hash(track.id().toUtf8(), QCryptographicHash::Sha256).toHex().left(32) + ".lrc";
}
void Player::openFile(const QUrl& url) {
    QFile f(url.toLocalFile());
    if (f.size() > 2'000'000 || !f.open(QIODevice::ReadOnly)) { message("Couldn’t open this file"); return; }
    const QByteArray data = f.readAll();
    const Lines parsed = Line::parse(QString::fromUtf8(data));
    if (parsed.isEmpty()) { message("No timed lines in this file"); return; }
    local[track.id()] = parsed;
    QFile shared(localFile());
    if (shared.open(QIODevice::WriteOnly)) { shared.setPermissions(QFile::ReadOwner | QFile::WriteOwner); shared.write(data); }
    loadLyrics();
    setPage("lyrics");
}
void Player::clearFile() { local.remove(track.id()); QFile::remove(localFile()); loadLyrics(); }
void Player::adjustTiming(int tenths) {
    if (lines.isEmpty()) { message("Timed lyrics needed"); return; }
    if (tenths) timing.adjust(tenths); else timing.reset();
    message("Lyrics · " + timing.label());
    emit lyricsChanged();
    emit moved();
}
bool Player::canFollow() const { return Follower::supported(); }
bool Player::follow() const { return follower->enabled(); }
void Player::setFollow(bool on) { follower->setEnabled(on); if (present()) loadLyrics(); emit followChanged(); }
QString Player::followStatus() const { return follower->status(); }
bool Player::matched() const { return follower->locked(); }
void Player::listenAgain() { follower->forget(); loadLyrics(); message("Listening again"); }

// MARK: Cover

QString Player::resolution() const {
    if (sourceSize.isEmpty()) return "No source artwork";
    return QString("%1 × %2 · %3").arg(sourceSize.width()).arg(sourceSize.height()).arg(m_album.isEmpty() ? "Source" : "Apple Music");
}
void Player::setHighResolution(bool on) { hd = on; store.setValue("cover/catalog", on); updateArt(true); emit coverChanged(); }
void Player::showArt(const QImage& image, const QUrl& page) {
    sourceSize = image.size();
    m_album = page;
    mood->setArt(image.isNull() ? image : enlarged(image));
    emit coverChanged();
}
void Player::updateArt(bool reset) {
    if (!reset && track.art == artAddress) return;
    const bool samePicture = track.art == artAddress && !reset;
    artAddress = track.art;
    const quint64 mine = ++artRound;
    if (track.art.isEmpty()) {
        // A new song often arrives a moment before its cover. Keep the old one until then.
        QTimer::singleShot(700, this, [this, mine] { if (mine == artRound) showArt({}, {}); });
        return;
    }
    Q_UNUSED(samePicture);
    library.artwork(track.art, [this, mine, item = track](const QImage& image) {
        if (mine != artRound) return;
        showArt(image, {});
        const bool musicApp = item.player == "spotify";
        if (!hd || image.isNull() || item.title.isEmpty() || item.artist.isEmpty()) return;
        if (!musicApp && (item.album.isEmpty() || item.duration < 20 || item.duration >= 1200)) return;
        if (image.width() >= 1400 || std::abs(image.width() - image.height()) >= image.width() * 0.1) return;
        library.cover(item, image, [this, mine](const QImage& big, const QUrl& page) { if (mine == artRound) showArt(big, page); });
    });
}
