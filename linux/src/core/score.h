#pragma once
#include "track.h"
#include <functional>

struct Range { int from = 0, to = 0; bool empty() const { return from >= to; } int size() const { return to - from; } bool has(int i) const { return i >= from && i < to; } };
struct WordCue { QString text; int line, ordinal; double start, end; };
struct CueFrame { int index; bool interlude; double wake, duration; };

// Every word of the lyrics with the moment it starts and ends.
struct Score {
    QVector<WordCue> words;
    QVector<Range> ranges;       // the words of each line
    Score() = default;
    Score(const Lines& lines, double duration);
    int cursor(double t) const;
    Range visible(int i, int before, int after) const;
    // All boundaries are on the media clock, including pause, seek and rate changes.
    CueFrame frame(double seconds) const;
    static bool isBreak(const QString& text);
    // Better times arrive while a word is on screen. Take them when that word
    // stays, or moves on by one after it had its moment. Otherwise finish this
    // line as it is and take the rest. Nothing means wait.
    static std::optional<Lines> swap(const Lines& old, const Lines& better, double duration, double now, bool force = false);
};

// Breaks the lyrics into short rows, and the rows into pages, before anything
// moves. A word always has its place, so nothing shifts when the next one comes.
struct Row { Range words; int line; QVector<double> centers, widths; double width; };
struct Rows {
    QVector<Row> rows;
    QVector<Range> pages;
    QVector<int> rowOf, pageOf;
    // `measure` gives the width of a word in ems.
    Rows() = default;
    Rows(const Score& score, bool caps, double widest, int tallest, const std::function<double(const QString&)>& measure);
};
