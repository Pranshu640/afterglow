#include "track.h"
#include "text.h"
#include <QRegularExpression>
#include <algorithm>
#include <limits>

double wallClock() { return wallFixed >= 0 ? wallFixed : QDateTime::currentMSecsSinceEpoch() / 1000.0; }

double Track::position(double at) const {
    const double value = elapsed + (playing ? std::max(0.0, at - stamp) * rate : 0);
    return std::max(0.0, std::min(duration > 0 ? duration : std::numeric_limits<double>::max(), value));
}
Track::Lookup Track::lookup() const {
    static const QRegularExpression site(R"((?i)\s*(?:\||-|–)\s*(?:YouTube(?: Music)?|Spotify|Apple Music)$)");
    static const QRegularExpression extra(R"((?i)\s*[\(\[][^)\]]*(?:official|video|lyric|audio|visuali[sz]er|4k|hd)[^)\]]*[\)\]])");
    static const QRegularExpression channel(R"((?i)\s*(- Topic|VEVO)$)");
    QString t = title, a = artist;
    t.remove(site);
    t.remove(extra);
    a.remove(channel);
    // Music apps publish a clean title. A browser often publishes "Artist - Title".
    if (player != "spotify") {
        for (const QString& d : {QStringLiteral(" - "), QStringLiteral(" – "), QStringLiteral(" — ")}) {
            const int at = t.indexOf(d);
            if (at < 0) continue;
            a = t.left(at);
            t = t.mid(at + d.size());
            break;
        }
    }
    return {t.trimmed(), a.trimmed()};
}

// Follow the full line interval for ordinary phrases. Bound a long silence
// after the phrase so a few words don't drift across an instrumental break.
double Line::estimatedEnd(double next) const {
    const double n = Text::tokens(text).size(), gap = next - time;
    if (gap > 0 && gap <= std::max(6.5, n * 1.15 + 1.5)) return next;
    return time + std::min(8.5, std::max(1.1, n * 0.55 + 0.6));
}
double Line::sweepEnd(double next) const {
    if (cues.isEmpty()) return estimatedEnd(next);
    if (cues.last().fraction >= 1) return cues.last().time;
    return std::min(next, cues.last().time + 1.25);
}
double Line::progress(double clock, double next) const {
    if (!(clock > time)) return 0;
    Cue anchor{time, 0};
    for (const Cue& cue : cues) {
        if (clock < cue.time) return anchor.fraction + (cue.fraction - anchor.fraction) * (clock - anchor.time) / std::max(0.001, cue.time - anchor.time);
        anchor = cue;
    }
    const double end = sweepEnd(next);
    return std::min(1.0, anchor.fraction + (1 - anchor.fraction) * std::max(0.0, clock - anchor.time) / std::max(0.001, end - anchor.time));
}
double Line::moment(double fraction, double next) const {
    Cue a{time, 0};
    for (const Cue& cue : cues) {
        if (cue.fraction >= fraction - 0.0001) {
            const double part = (fraction - a.fraction) / std::max(0.0001, cue.fraction - a.fraction);
            return a.time + (cue.time - a.time) * std::min(1.0, std::max(0.0, part));
        }
        a = cue;
    }
    const double end = sweepEnd(next);
    return a.time + (end - a.time) * (fraction - a.fraction) / std::max(0.0001, 1 - a.fraction);
}
Lines Line::parse(const QString& source) {
    static const QRegularExpression tag(R"(\[(\d{1,4}):(\d{1,2}(?:[.:]\d+)?)\])"), word(R"(<(\d{1,4}):(\d{1,2}(?:[.:]\d+)?)>)"), rows(R"(\r\n|[\n\r\x{2028}\x{2029}\x{85}\f\v])");
    auto seconds = [](const QRegularExpressionMatch& m) {
        return m.captured(1).toDouble() * 60 + m.captured(2).replace(':', '.').toDouble();
    };
    Lines result;
    double adjustment = 0;
    for (const QString& row : source.split(rows)) {
        if (row.startsWith("[offset:", Qt::CaseInsensitive)) {
            bool ok = false;
            const double n = row.mid(8).chopped(row.size() > 8 ? 1 : 0).toDouble(&ok);
            if (ok && std::isfinite(n)) adjustment = n / 1000;
        }
        QVector<QRegularExpressionMatch> matches;
        for (auto it = tag.globalMatch(row); it.hasNext();) matches.append(it.next());
        if (matches.isEmpty()) continue;
        const QString raw = row.mid(matches.last().capturedEnd()).trimmed();
        QString text;
        int cursor = 0;
        QVector<QPair<double, int>> timings;
        for (auto it = word.globalMatch(raw); it.hasNext();) {
            const auto stamp = it.next();
            text += raw.mid(cursor, stamp.capturedStart() - cursor);
            timings.append({seconds(stamp), Text::count(text)});
            cursor = stamp.capturedEnd();
        }
        text += raw.mid(cursor);
        const QString clean = text.trimmed();
        if (clean.isEmpty()) continue;
        int lead = 0;
        while (lead < text.size() && text[lead].isSpace()) ++lead;
        const double length = Text::count(clean), baseline = seconds(matches[0]);
        for (const auto& m : matches) {
            const double start = seconds(m);
            Line line{start, clean, {}};
            for (const auto& [time, index] : timings)
                line.cues.append({std::max(start, time + start - baseline), std::min(1.0, std::max(0, index - lead) / length)});
            result.append(line);
        }
    }
    std::stable_sort(result.begin(), result.end(), [](const Line& a, const Line& b) { return a.time < b.time; });
    for (Line& line : result) {
        line.time = std::max(0.0, line.time - adjustment);
        for (Cue& c : line.cues) c.time = std::max(0.0, c.time - adjustment);
    }
    return result;
}

const Song* Song::best(const QVector<Song>& songs, const Track& track) {
    const auto key = track.lookup();
    const QString t = Text::normalized(key.title), a = Text::normalized(key.artist);
    const Song* best = nullptr;
    double high = -1;
    for (const Song& song : songs) {
        const QString title = Text::normalized(song.trackName), artist = Text::normalized(song.artistName);
        const bool exact = t == title;
        if (!exact && !(std::min(t.size(), title.size()) >= 5 && (title.startsWith(t) || t.startsWith(title)))) continue;
        const bool matches = !a.isEmpty() && !artist.isEmpty() && (a.contains(artist) || artist.contains(a));
        const double diff = track.duration > 0 && song.duration > 0 ? std::abs(track.duration - song.duration) : 999;
        if (!matches && !(exact && diff < 3)) continue;
        const bool synced = !song.synced.isEmpty();
        if (!synced && song.plain.isEmpty() && !song.instrumental) continue;
        const double score = (exact ? 4 : 0) + (matches ? 4 : 0) + (synced ? 6 : 0) + std::max(0.0, 5 - diff * 0.6);
        if (score > high) { best = &song; high = score; }
    }
    return best;
}
QString clockText(double t) {
    const int n = int(std::max(0.0, std::min(31536000.0, t)));
    if (n >= 3600) return QString::asprintf("%d:%02d:%02d", n / 3600, n / 60 % 60, n % 60);
    return QString::asprintf("%d:%02d", n / 60, n % 60);
}
