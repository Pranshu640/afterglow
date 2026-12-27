#include "library.h"
#include "core/text.h"
#include "mood.h"
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSet>
#include <QStandardPaths>
#include <QThreadPool>
#include <QTimer>
#include <QUrlQuery>

static QString cacheFolder() {
    const QString f = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + "/afterglow";
    QDir().mkpath(f + "/lyrics");
    return f;
}
static QString lyricFile(const Track& t) {
    return cacheFolder() + "/lyrics/" + QCryptographicHash::hash((t.id() + QString::number(int(t.duration))).toUtf8(), QCryptographicHash::Sha256).toHex() + ".json";
}

Library::Library(QObject* parent) : QObject(parent) { net.setRedirectPolicy(QNetworkRequest::NoLessSafeRedirectPolicy); }

void Library::get(const QUrl& url, int seconds, qint64 most, Body done) {
    QNetworkRequest request(url);
    request.setHeader(QNetworkRequest::UserAgentHeader, "Afterglow/" AFTERGLOW_VERSION " (Linux; +https://github.com/Pranshu640/afterglow)");
    request.setTransferTimeout(seconds * 1000);
    request.setAttribute(QNetworkRequest::CookieSaveControlAttribute, QNetworkRequest::Manual);
    request.setAttribute(QNetworkRequest::CookieLoadControlAttribute, QNetworkRequest::Manual);
    QNetworkReply* reply = net.get(request);
    connect(reply, &QNetworkReply::downloadProgress, reply, [reply, most](qint64 got, qint64) { if (got > most) reply->abort(); });
    connect(reply, &QNetworkReply::finished, this, [reply, done = std::move(done)] {
        reply->deleteLater();
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        done(reply->error() == QNetworkReply::NoError ? (status ? status : 200) : status >= 400 ? status : 0, reply->readAll());
    });
}

// MARK: Lyrics

static Song song(const QJsonObject& o) {
    Song s;
    s.trackName = o["trackName"].toString();
    s.artistName = o["artistName"].toString();
    s.duration = o["duration"].toDouble();
    s.synced = o["syncedLyrics"].toString();
    s.plain = o["plainLyrics"].toString();
    s.instrumental = o["instrumental"].toBool();
    for (const auto& l : o["timed"].toArray()) {
        const auto row = l.toArray();
        Line line{row[0].toDouble(), row[1].toString(), {}};
        const auto cues = row[2].toArray();
        for (int i = 0; i + 1 < cues.size(); i += 2) line.cues.append({cues[i].toDouble(), cues[i + 1].toDouble()});
        s.timed.append(line);
    }
    return s;
}
QVector<Song> Library::results(const QByteArray& json) {
    QVector<Song> out;
    for (const auto& v : QJsonDocument::fromJson(json).array()) out.append(song(v.toObject()));
    return out;
}
Song Library::decode(const QByteArray& json) { return song(QJsonDocument::fromJson(json).object()); }
QByteArray Library::encode(const Song& s) {
    QJsonArray timed;
    for (const Line& l : s.timed) {
        QJsonArray cues;
        for (const Cue& c : l.cues) { cues.append(c.time); cues.append(c.fraction); }
        timed.append(QJsonArray{l.time, l.text, cues});
    }
    return QJsonDocument(QJsonObject{{"trackName", s.trackName}, {"artistName", s.artistName}, {"duration", s.duration}, {"syncedLyrics", s.synced}, {"plainLyrics", s.plain}, {"instrumental", s.instrumental}, {"timed", timed}}).toJson(QJsonDocument::Compact);
}
static void save(const QString& path, const QByteArray& data) {
    QSaveFile f(path);
    if (f.open(QIODevice::WriteOnly)) { f.write(data); f.commit(); }
}
void Library::lyrics(const Track& track, std::function<void(Result, const Song&)> done) {
    const quint64 mine = ++round;
    QFile kept(lyricFile(track));
    if (QFileInfo(kept).lastModified().daysTo(QDateTime::currentDateTime()) < 30 && kept.open(QIODevice::ReadOnly)) {
        const Song s = decode(kept.readAll());
        if (!s.synced.isEmpty() || !s.plain.isEmpty() || s.instrumental) { done(Found, s); return; }
    }
    // Skipping through songs shouldn't ask for every one of them.
    QTimer::singleShot(600, this, [this, track, mine, done] { if (mine == round) ask(0, track, mine, done); });
}
void Library::ask(int step, const Track& track, quint64 mine, std::function<void(Result, const Song&)> done) {
    const auto key = track.lookup();
    if (step == 0 && key.artist.isEmpty()) step = 1;
    static const QString server = qEnvironmentVariable("AFTERGLOW_LRCLIB", "https://lrclib.net");
    QUrl url(server + "/api/search");
    QUrlQuery q;
    q.addQueryItem("track_name", QString::fromLatin1(QUrl::toPercentEncoding(key.title)));
    if (step == 0) q.addQueryItem("artist_name", QString::fromLatin1(QUrl::toPercentEncoding(key.artist)));
    url.setQuery(q.toString(QUrl::FullyEncoded), QUrl::StrictMode);
    get(url, 12, 8'000'000, [=, this](int status, const QByteArray& body) {
        if (mine != round) return;
        if (status != 200) { done(Offline, {}); return; }
        const auto songs = results(body);
        if (const Song* match = Song::best(songs, track)) {
            const Song s = *match;
            save(lyricFile(track), encode(s));
            done(Found, s);
            // A hand-timed version of the same recording beats one time per line.
            if (!s.synced.contains('<')) handTimed(track, s, mine, done);
            return;
        }
        if (step == 0) QTimer::singleShot(500, this, [=, this] { if (mine == round) ask(1, track, mine, done); });
        else done(Missing, {});
    });
}
static const QString root = "https://raw.githubusercontent.com/amll-dev/amll-ttml-db/main/";
void Library::index(std::function<void()> done) {
    if (!entries.isEmpty()) { done(); return; }
    const QString path = cacheFolder() + "/word-index.jsonl";
    auto read = [this, done](const QByteArray& data) {
        QThreadPool::globalInstance()->start([this, data, done] {
            QVector<Entry> list;
            for (const QByteArray& row : data.split('\n')) {
                const auto o = QJsonDocument::fromJson(row).object();
                const QString file = o["rawLyricFile"].toString();
                if (file.isEmpty() || file.contains('/')) continue;
                QStringList titles, artists;
                for (const auto& m : o["metadata"].toArray()) {
                    const auto pair = m.toArray();
                    for (const auto& v : pair.at(1).toArray()) {
                        const QString n = Text::normalized(v.toString());
                        if (pair.at(0).toString() == "artists" && n.size() > 1) artists.append(n);
                        if (pair.at(0).toString() == "musicName" && !n.isEmpty() && !titles.contains(n)) titles.append(n);
                    }
                }
                for (const QString& t : titles) list.append({t, file, artists});
            }
            QMetaObject::invokeMethod(this, [this, list, done] { entries = list; done(); });
        });
    };
    QFile kept(path);
    if (QFileInfo(kept).lastModified().daysTo(QDateTime::currentDateTime()) < 7 && kept.open(QIODevice::ReadOnly)) { read(kept.readAll()); return; }
    get(QUrl(root + "metadata/raw-lyrics-index.jsonl"), 30, 60'000'000, [path, read](int status, const QByteArray& body) {
        if (status != 200) return;
        save(path, body);
        read(body);
    });
}
void Library::handTimed(const Track& track, const Song& s, quint64 mine, std::function<void(Result, const Song&)> done) {
    const auto key = track.lookup();
    const QString title = Text::normalized(key.title), artist = Text::normalized(key.artist);
    if (title.isEmpty() || artist.isEmpty()) return;
    index([=, this] {
        if (mine != round) return;
        QStringList files;
        for (const Entry& e : entries) {
            if (e.title != title) continue;
            for (const QString& a : e.artists) if (a == artist || artist.contains(a) || a.contains(artist)) { files.prepend(e.file); break; }
        }
        // Later entries are revisions of earlier ones.
        tryFiles(files.mid(0, 3), track, s, mine, done);
    });
}
void Library::tryFiles(QStringList files, const Track& track, const Song& s, quint64 mine, std::function<void(Result, const Song&)> done) {
    if (files.isEmpty() || mine != round) return;
    const QString file = files.takeFirst();
    get(QUrl(root + "raw-lyrics/" + file), 20, 3'000'000, [=, this](int status, const QByteArray& body) {
        if (mine != round) return;
        const Lines timed = status == 200 ? HandTimed::parse(body) : Lines();
        if (HandTimed::fits(timed, Line::parse(s.synced), track.duration)) {
            Song better = s;
            better.timed = timed;
            save(lyricFile(track), encode(better));
            done(Found, better);
        } else tryFiles(files, track, s, mine, done);
    });
}

// MARK: Covers

double Library::distance(const QVector<uchar>& a, const QVector<uchar>& b) {
    double total = 0;
    for (int i = 0; i < a.size(); ++i) if (i % 4 != 3) total += std::abs(int(a[i]) - int(b[i]));
    return total / (a.size() * 3 / 4);
}
static QImage decodeImage(const QByteArray& data) {
    QImage i = QImage::fromData(data);
    if (i.isNull()) return i;
    if (std::max(i.width(), i.height()) > 1800) i = i.scaled(1800, 1800, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    return i.convertToFormat(QImage::Format_RGB32);
}
void Library::artwork(const QString& address, std::function<void(const QImage&)> done) {
    if (address.startsWith("data:")) {
        const int comma = address.indexOf(',');
        const QByteArray body = address.mid(comma + 1).toUtf8();
        done(decodeImage(address.left(comma).endsWith("base64") ? QByteArray::fromBase64(body) : QByteArray::fromPercentEncoding(body)));
        return;
    }
    QUrl url(address);
    if (url.isLocalFile() || address.startsWith('/')) {
        QFile f(url.isLocalFile() ? url.toLocalFile() : address);
        done(f.size() < 40'000'000 && f.open(QIODevice::ReadOnly) ? decodeImage(f.readAll()) : QImage());
        return;
    }
    if (url.scheme() != "https" && url.scheme() != "http") { done({}); return; }
    // Spotify used to publish addresses that no longer answer.
    if (url.host() == "open.spotify.com" && url.path().startsWith("/image/")) url = QUrl("https://i.scdn.co" + url.path());
    get(url, 12, 12'000'000, [done](int status, const QByteArray& body) { done(status == 200 ? decodeImage(body) : QImage()); });
}
static QString cleaned(const QString& s) {
    static const QRegularExpression extra(R"((?i)(?:\s*-\s*(?:single|ep)$|\s*[\(\[]feat\.?.*[\)\]]$))");
    return Text::normalized(QString(s).remove(extra));
}
void Library::cover(const Track& track, const QImage& original, std::function<void(const QImage&, const QUrl&)> done) {
    const quint64 mine = ++coverRound;
    const auto key = track.lookup();
    static const QRegularExpression others(R"((?i)(?:,| & | and | feat\.? ).*$)");
    const QString artist = QString(key.artist).remove(others);
    auto search = [=, this](const QString& term, std::function<void()> none) {
        const double here = wallClock();
        searches.erase(std::remove_if(searches.begin(), searches.end(), [&](double t) { return here - t > 60; }), searches.end());
        if (searches.size() >= 18) return;
        searches.append(here);
        QUrl url("https://itunes.apple.com/search");
        QUrlQuery q{{"media", "music"}, {"entity", "song"}, {"limit", "15"}, {"country", "US"}, {"term", QString::fromLatin1(QUrl::toPercentEncoding(term))}};
        url.setQuery(q.toString(QUrl::FullyEncoded), QUrl::StrictMode);
        get(url, 12, 4'000'000, [=, this](int status, const QByteArray& body) {
            if (mine != coverRound || status != 200) return;
            QVector<Release> list;
            for (const auto& v : QJsonDocument::fromJson(body).object()["results"].toArray()) {
                const auto o = v.toObject();
                Release r{o["trackName"].toString(), o["artistName"].toString(), o["collectionName"].toString(), o["trackTimeMillis"].toDouble() / 1000, QUrl(o["artworkUrl100"].toString()), QUrl(o["collectionViewUrl"].toString()), -1};
                const QString name = cleaned(r.track), who = cleaned(r.artist), by = cleaned(key.artist), release = cleaned(r.album), album = cleaned(track.album);
                if (who.isEmpty() || by.isEmpty() || !(by == who || by.contains(who) || who.contains(by))) continue;
                const bool sameAlbum = !album.isEmpty() && release == album;
                if (name.isEmpty() || (name != cleaned(key.title) && name != cleaned(track.title))) {
                    // The catalog can miss a song but list the rest of its album, which has the same cover.
                    const bool edition = std::min(album.size(), release.size()) >= 4 && (release.startsWith(album) || album.startsWith(release));
                    r.rank = who == by && (sameAlbum || edition) ? (sameAlbum ? 3 : 1) : -1;
                } else r.rank = 4 + (sameAlbum ? 10 : 0) + (who == by ? 4 : 0) + (std::abs(r.seconds - track.duration) < 3 ? 4 : 0);
                if (r.rank >= 0) list.append(r);
            }
            std::stable_sort(list.begin(), list.end(), [](const Release& a, const Release& b) { return a.rank > b.rank; });
            QSet<QString> seen;
            QVector<Release> unique;
            for (const Release& r : list) if (!seen.contains(r.thumb.toString())) { seen.insert(r.thumb.toString()); unique.append(r); }
            release(unique, 0, 0, original, mine, done, none);
        });
    };
    QTimer::singleShot(280, this, [=, this] {
        if (mine != coverRound) return;
        search(artist + " " + key.title, [=] { if (!track.album.isEmpty()) search(artist + " " + track.album, [] {}); });
    });
}
void Library::release(QVector<Release> list, int at, int tried, const QImage& original, quint64 mine, std::function<void(const QImage&, const QUrl&)> done, std::function<void()> none) {
    if (mine != coverRound) return;
    if (at >= list.size() || tried >= 4) { none(); return; }
    const Release r = list[at];
    auto next = [=, this] { release(list, at + 1, tried + 1, original, mine, done, none); };
    if (r.thumb.scheme() != "https" || !r.thumb.host().endsWith(".mzstatic.com")) { next(); return; }
    get(r.thumb, 8, 2'000'000, [=, this](int status, const QByteArray& body) {
        const QImage small = status == 200 ? decodeImage(body) : QImage();
        // A small color grid rejects different covers for singles, remixes and compilations.
        if (small.isNull() || distance(coverGrid(original), coverGrid(small)) >= 26) { next(); return; }
        sizes(r, {1600, 1000, 600}, original, mine, done, next);
    });
}
void Library::sizes(const Release& r, QVector<int> edges, const QImage& original, quint64 mine, std::function<void(const QImage&, const QUrl&)> done, std::function<void()> none) {
    if (mine != coverRound) return;
    if (edges.isEmpty() || edges.first() <= original.width()) { none(); return; }
    const int edge = edges.takeFirst();
    QUrl url = r.thumb;
    url.setPath(url.path().section('/', 0, -2) + QString("/%1x%1bb.jpg").arg(edge));
    get(url, 12, 12'000'000, [=, this](int status, const QByteArray& body) {
        if (mine != coverRound) return;
        const QImage big = status == 200 ? decodeImage(body) : QImage();
        if (big.width() <= original.width()) { sizes(r, edges, original, mine, done, none); return; }
        if (distance(coverGrid(original), coverGrid(big)) >= 26) { none(); return; }
        done(big, r.page.scheme() == "https" && r.page.host() == "music.apple.com" ? r.page : QUrl());
    });
}
