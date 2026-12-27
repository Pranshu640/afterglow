#pragma once
#include <QDateTime>
#include <QString>
#include <QUrl>
#include <QVector>
#include <cmath>
#include <optional>

double wallClock();             // seconds since 1970
inline double wallFixed = -1;   // a recording moves the clock by hand

struct Track {
    // `player` is the stable name of the source, such as "spotify" or "firefox".
    QString title, artist, album, player, art;
    double duration = 0, elapsed = 0, stamp = 0, rate = 0;
    std::optional<double> bpm;
    bool playing = false, canNext = false, canPrevious = false, canSeek = false, canPlay = false, canPause = false, canRaise = false;
    bool sure = false;            // this position was measured, not reported in passing
    std::optional<bool> shuffle;
    std::optional<int> loop;      // 0 off, 1 this song, 2 everything
    QString id() const { return player + QChar(0x1F) + title + QChar(0x1F) + artist; }
    bool present() const { return !player.isEmpty(); }
    bool seekable() const { return present() && duration > 0 && canSeek; }
    double position(double at = wallClock()) const;
    struct Lookup { QString title, artist; };
    Lookup lookup() const;
};

struct Cue { double time, fraction; bool operator==(const Cue& o) const { return time == o.time && fraction == o.fraction; } };
struct Line {
    double time = 0;
    QString text;
    QVector<Cue> cues;
    bool operator==(const Line& o) const { return time == o.time && text == o.text && cues == o.cues; }
    double estimatedEnd(double next) const;
    double sweepEnd(double next) const;
    double progress(double clock, double next) const;
    double moment(double fraction, double next) const;   // when the highlight gets there
    static QVector<Line> parse(const QString& lrc);
};
using Lines = QVector<Line>;

struct Song {
    QString trackName, artistName, synced, plain;
    double duration = 0;
    bool instrumental = false;
    Lines timed;
    static const Song* best(const QVector<Song>& songs, const Track& track);
};
QString clockText(double seconds);
