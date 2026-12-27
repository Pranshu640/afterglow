#include "score.h"
#include "text.h"
#include <algorithm>
#include <limits>
static const double inf = std::numeric_limits<double>::infinity();

Score::Score(const Lines& lines, double duration) {
    for (int i = 0; i < lines.size(); ++i) {
        const Line& line = lines[i];
        const int first = words.size();
        const double next = i + 1 < lines.size() ? lines[i + 1].time : duration;
        const auto tokens = Text::tokens(line.text);
        if (tokens.isEmpty() || isBreak(line.text)) { ranges.append({first, first}); continue; }
        const double expected = std::max(line.estimatedEnd(next), (line.cues.isEmpty() ? line.time : line.cues.last().time) + 0.45);
        const double end = next > line.time ? std::min(next, expected) : expected;
        QVector<QPair<double, double>> anchors{{0, line.time}};
        // Several enhanced LRC editors place the next timestamp before the
        // space. Snap those anchors to the next token boundary.
        const auto at = Text::breaks(line.text);
        const int count = at.size() - 1;
        for (const Cue& cue : line.cues) {
            if (cue.time < anchors.last().second || cue.time > end) continue;
            int offset = int(std::round(cue.fraction * count));
            while (offset < count && line.text[at[offset]].isSpace()) ++offset;
            const double boundary = double(offset) / count;
            if (boundary == 0) anchors[0] = {0, cue.time};
            else if (boundary > anchors.last().first) anchors.append({boundary, cue.time});
        }
        if (anchors.last().first < 1) anchors.append({1, end});
        QVector<double> times;
        int segment = 1;
        for (int k = 0; k < tokens.size(); ++k) {
            const double fraction = double(tokens[k].start) / count;
            // Smoothly distribute unmarked words between the two nearest real timestamps.
            while (segment < anchors.size() - 1 && anchors[segment].first <= fraction) ++segment;
            const auto lo = anchors[segment - 1], hi = anchors[segment];
            double progress = std::max(0.0, (fraction - lo.first) / std::max(0.0001, hi.first - lo.first));
            if (line.cues.isEmpty()) progress = 0.46 * progress + 0.54 * k / tokens.size();
            times.append(lo.second + progress * (hi.second - lo.second));
        }
        times.append(anchors.last().second);
        for (int k = 0; k < tokens.size(); ++k) words.append({tokens[k].text, i, k, times[k], times[k + 1]});
        ranges.append({first, int(words.size())});
    }
}
int Score::cursor(double t) const {
    int l = 0, h = words.size();
    while (l < h) {
        const int mid = (l + h) / 2;
        if (words[mid].start <= t) l = mid + 1; else h = mid;
    }
    return l - 1;
}
Range Score::visible(int i, int before, int after) const {
    const int start = std::max(0, i - before);
    return {start, std::max(start, std::min(i + after + 1, int(words.size())))};
}
CueFrame Score::frame(double seconds) const {
    const int i = cursor(seconds);
    const double next = i + 1 < words.size() ? words[i + 1].start : inf;
    const double end = i < 0 ? -inf : words[i].end + 0.40;
    const bool rest = next - end >= 1.05, gap = i < 0 || (rest && seconds >= end);
    const double interval = i < 0 ? 0.4 : next - words[i].start;
    return {i, gap, rest && !gap ? end : next, std::min(0.34, std::max(0.085, interval * 0.84))};
}
bool Score::isBreak(const QString& text) {
    static const QString marks = QString::fromUtf8("♫♬♪♩🎵🎶[]()….- ");
    int a = 0, b = text.size();
    auto skip = [&](QChar c) { return c.isSpace() || marks.contains(c); };
    while (a < b && skip(text[a])) ++a;
    while (b > a && skip(text[b - 1])) --b;
    static const QStringList names{"instrumental", "instrumental break", "music interlude", "instrumental solo", "guitar solo"};
    const QString key = text.mid(a, b - a).toLower();
    return key.isEmpty() || names.contains(key);
}
std::optional<Lines> Score::swap(const Lines& old, const Lines& better, double duration, double now, bool force) {
    const Score score(old, duration), fresh(better, duration);
    const int k = score.cursor(now);
    if (k < 0 || score.words.size() != fresh.words.size() || old.size() != better.size()) return better;
    auto calm = [&](const Score& next) {
        const int n = next.cursor(now);
        if (n != k && (n != k + 1 || now - score.words[k].start < 0.18)) return false;
        return n + 1 >= next.words.size() || next.words[n + 1].start > now + (n == k ? 0.02 : 0.14);
    };
    if (calm(fresh)) return better;
    // Far apart means the song was in the wrong place, so go there.
    if (std::abs(fresh.words[k].start - score.words[k].start) > 2.5 || force) return better;
    Lines mixed = better;
    const int line = score.words[k].line;
    for (int i = 0; i <= line; ++i) mixed[i] = old[i];
    if (line + 1 < mixed.size() && mixed[line + 1].time <= now) return std::nullopt;
    return calm(Score(mixed, duration)) ? std::optional<Lines>(mixed) : std::nullopt;
}

Rows::Rows(const Score& score, bool caps, double widest, int tallest, const std::function<double(const QString&)>& measure) {
    const double space = 0.27;
    for (int line = 0; line < score.ranges.size(); ++line) {
        const Range range = score.ranges[line];
        if (range.empty()) continue;
        QVector<double> widths;
        double total = 0;
        for (int k = range.from; k < range.to; ++k) {
            widths.append(measure(caps ? score.words[k].text.toUpper() : score.words[k].text));
            total += widths.last();
        }
        total += space * (widths.size() - 1);
        // Even rows look better than a full one with a word left over.
        const double aim = total / std::max(1, int(std::ceil(total / widest)));
        int start = 0, first = rows.size();
        double sum = 0;
        auto close = [&](int end) {
            double x = 0;
            Row row;
            for (int k = start; k < end; ++k) { row.centers.append(x + widths[k] / 2); x += widths[k] + space; }
            row.width = x - space;
            for (double& c : row.centers) c -= row.width / 2;
            row.words = {range.from + start, range.from + end};
            row.line = line;
            row.widths = widths.mid(start, end - start);
            for (int k = start; k < end; ++k) rowOf.append(rows.size());
            rows.append(row);
            start = end;
            sum = 0;
        };
        for (int k = 0; k < widths.size(); ++k) {
            const double more = sum + widths[k] + (k > start ? space : 0);
            if (k > start && (more > widest || more - aim > aim - sum)) { close(k); sum = widths[k]; }
            else sum = more;
        }
        close(widths.size());
        // Split the rows of this line into pages of about the same height.
        const int last = rows.size(), parts = (last - first + tallest - 1) / tallest;
        for (int p = 0; p < parts; ++p) {
            const int end = first + (last - first) / (parts - p);
            for (int r = first; r < end; ++r) for (int n = 0; n < rows[r].words.size(); ++n) pageOf.append(pages.size());
            pages.append({first, end});
            first = end;
        }
    }
}
