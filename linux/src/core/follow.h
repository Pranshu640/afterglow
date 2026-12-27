#pragma once
#include "score.h"
#include <QMap>

struct Heard { QString key; double start, end, confidence; };
struct Word { QString key; int line, ordinal; double weight, fraction, time; };

// Most synced lyrics carry one timestamp per line. This works out when each
// word is sung: from words heard in the audio when there are any, and from
// syllables and the pace of the song everywhere else.
namespace WordTimes {
int syllables(const QString& key);
double pace(const Lines& lines);
double span(const QString& text, double gap, double pace);
QVector<Word> words(const Lines& lines, double duration);
// Rebuild the lines with a timestamp on every word. `heard` holds the time of
// each word that was recognized, `shift` moves the ones that were not.
Lines retimed(const Lines& lines, double duration, const QMap<int, double>& heard = {}, double shift = 0);
}

// Finds the words of the lyrics in what was recognized. The lyrics are known,
// so half-understood words still count when they fall in the right order.
namespace Align {
struct Match { QMap<int, double> words; double offset = 0; };
double median(QVector<double> v);
double likeness(const QString& a, const QString& b);
// `near` is the offset found earlier in the song, if there is one.
std::optional<Match> match(const QVector<Heard>& heard, const QVector<Word>& words, std::optional<double> near);
}

// Word times set by hand, from the open AMLL TTML database (CC0).
namespace HandTimed {
Lines parse(const QByteArray& ttml);
// The same recording: most lines agree with the ones already found.
bool fits(const Lines& timed, const Lines& lines, double duration);
}

// Estimates periodicity from changes in loudness, with one value every 10 ms.
class TempoMeter {
public:
    std::optional<double> add(double level);
private:
    QVector<double> energy;
    double last = 0;
    int ticks = 0;
};
