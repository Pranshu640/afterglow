#include "follow.h"
#include "text.h"
#include <QSet>
#include <QXmlStreamReader>
#include <algorithm>
#include <limits>
static const double inf = std::numeric_limits<double>::infinity();

namespace WordTimes {
// Fitted on hand-timed songs from the open AMLL database.
static const double base = 1.0, hold = 2.5, longest = 1.8, reach = 0.6, tail = 1.0, squeeze = 0.35;

int syllables(const QString& key) {
    static const QString vowels = "aeiouy";
    int n = 0;
    bool inside = false;
    for (QChar c : key) {
        const bool v = vowels.contains(c);
        if (v && !inside) ++n;
        inside = v;
    }
    if (n > 1 && key.endsWith("e") && !key.endsWith("le") && !key.endsWith("ee")) --n;
    if (n > 1 && key.endsWith("ed") && !key.endsWith("ted") && !key.endsWith("ded")) --n;
    return std::max(1, n);
}
static double total(const QString& text) {
    double sum = hold;
    for (const auto& t : Text::tokens(text)) sum += base + syllables(Text::key(t.text));
    return sum;
}
// A line rarely lasts until the next one starts. The tightest lines give the
// pace of the song, and that says how long the others really take.
double pace(const Lines& lines) {
    QVector<double> rates;
    for (int i = 0; i + 1 < lines.size(); ++i) {
        if (Score::isBreak(lines[i].text)) continue;
        const double gap = lines[i + 1].time - lines[i].time;
        if (gap > 0.2) rates.append(gap / total(lines[i].text));
    }
    if (rates.isEmpty()) return 0.3;
    std::sort(rates.begin(), rates.end());
    return std::min(0.6, std::max(0.1, rates[int(rates.size() * 0.06)]));
}
double span(const QString& text, double gap, double pace) {
    const double own = total(text) * pace;
    if (!(gap > 0 && own < gap)) return gap > 0 ? gap : own;
    return own + (std::min(gap, own * longest) - own) * reach;
}
QVector<Word> words(const Lines& lines, double duration) {
    const double speed = pace(lines);
    QVector<Word> result;
    for (int i = 0; i < lines.size(); ++i) {
        const Line& line = lines[i];
        if (Score::isBreak(line.text)) continue;
        const double chars = Text::count(line.text);
        const double next = i + 1 < lines.size() ? lines[i + 1].time : std::max(duration, line.time + 12);
        const double length = span(line.text, next - line.time, speed), all = total(line.text);
        double sum = 0;
        int k = 0;
        for (const auto& token : Text::tokens(line.text)) {
            const QString key = Text::key(token.text);
            const double weight = base + syllables(key), fraction = token.start / chars;
            const double time = line.cues.isEmpty() ? line.time + sum / all * length : line.moment(fraction, next);
            result.append({key, i, k++, weight, fraction, time});
            sum += weight;
        }
    }
    return result;
}
using Marks = QVector<QPair<int, double>>;
// Two heard words that leave no room for the words between them can't both be
// right. Drop the one that disagrees with the rest of the line.
static Marks agreed(Marks kept, const QVector<double>& weights, double rate) {
    auto upTo = [&](int n) { double s = 0; for (int i = 0; i < n; ++i) s += weights[i]; return s; };
    while (kept.size() > 1) {
        int k = 0;
        for (int i = 1; i < kept.size() && !k; ++i) {
            const double need = (upTo(kept[i].first) - upTo(kept[i - 1].first)) * rate;
            if (kept[i].second - kept[i - 1].second < std::max(0.05 * (kept[i].first - kept[i - 1].first), need * squeeze)) k = i;
        }
        if (!k) break;
        auto strain = [&](int i) {
            QVector<double> gaps;
            for (int j = 0; j < kept.size(); ++j) if (j != i) gaps.append(std::abs((kept[i].second - kept[j].second) - (upTo(kept[i].first) - upTo(kept[j].first)) * rate));
            return Align::median(gaps);
        };
        kept.remove(strain(k) >= strain(k - 1) ? k : k - 1);
    }
    return kept;
}
Lines retimed(const Lines& lines, double duration, const QMap<int, double>& heard, double shift) {
    const auto words = WordTimes::words(lines, duration);
    if (words.isEmpty()) return lines;
    const double speed = pace(lines);
    QMap<int, Range> ranges;
    for (int n = 0; n < words.size(); ++n) {
        auto it = ranges.find(words[n].line);
        if (it == ranges.end()) ranges.insert(words[n].line, {n, n + 1}); else it->to = n + 1;
    }
    auto phrase = [&](const Range& r) {
        QStringList keys;
        for (int n = r.from; n < r.to; ++n) keys.append(words[n].key);
        return keys.join(' ');
    };
    // A chorus is usually sung the same way each time.
    QMap<QString, Marks> spoken;
    QVector<double> rates;
    for (const Range& r : ranges) {
        QVector<int> known;
        for (int n = r.from; n < r.to; ++n) if (heard.contains(n)) known.append(n);
        if (known.size() * 10 >= r.size() * 6 && known.size() >= 2) {
            const QString text = phrase(r);
            if (spoken.value(text).size() < known.size()) {
                Marks m;
                for (int n : known) m.append({n - r.from, heard[n]});
                spoken[text] = m;
            }
        }
        // Lines that were heard also show how fast this singer really goes.
        if (known.size() >= 3) {
            const int a = known.first(), b = known.last();
            double weight = 0;
            for (int n = a; n < b; ++n) weight += words[n].weight;
            if (heard[b] > heard[a]) rates.append((heard[b] - heard[a]) / weight);
        }
    }
    std::optional<double> tempo;
    if (rates.size() >= 3) {
        std::sort(rates.begin(), rates.end());
        tempo = std::min(0.8, std::max(0.08, rates[rates.size() / 2]));
    }
    Lines out = lines;
    QVector<double> starts;
    for (const Line& l : lines) starts.append(l.time + shift);
    QMap<int, QVector<double>> plan;
    QMap<int, double> ends;
    for (auto it = ranges.cbegin(); it != ranges.cend(); ++it) {
        const int i = it.key();
        const Range r = it.value();
        Marks marks;
        for (int n = r.from; n < r.to; ++n) if (heard.contains(n)) marks.append({n - r.from, heard[n]});
        const double begins = words[r.from].time + shift;
        if (marks.isEmpty()) {
            const Marks twin = spoken.value(phrase(r));
            if (!twin.isEmpty()) {
                // Line up the borrowed phrasing with this line's own start.
                const double origin = begins + (words[r.from + twin[0].first].time - words[r.from].time);
                for (const auto& m : twin) marks.append({m.first, origin + m.second - twin[0].second});
            }
        }
        QVector<double> weights, times;
        for (int n = r.from; n < r.to; ++n) { weights.append(words[n].weight); times.append(words[n].time + shift); }
        marks = agreed(marks, weights, tempo.value_or(speed));
        if (marks.isEmpty() && tempo && lines[i].cues.isEmpty()) {
            double own = 0;
            for (double w : weights) own += w;
            own *= *tempo;
            const double gap = i + 1 < lines.size() ? lines[i + 1].time - lines[i].time : own;
            const double rate = gap > 0.2 && gap < own ? gap / own * *tempo : *tempo;
            double at = begins;
            for (int k = 0; k < times.size(); ++k) { times[k] = at; at += weights[k] * rate; }
            ends[i] = at + hold * 0.5 * rate;
        }
        if (!marks.isEmpty()) {
            const auto first = marks.first(), last = marks.last();
            QVector<double> prefix{0};
            for (double w : weights) prefix.append(prefix.last() + w);
            const double usual = tempo.value_or(speed);
            const double known = marks.size() > 1 ? (last.second - first.second) / std::max(0.1, prefix[last.first] - prefix[first.first]) : usual;
            const double rate = std::min(usual * 2.2, std::max(usual * 0.5, known));
            if (first.first > 0) {
                // Trust the published start unless the singer got there first.
                const double begin = std::min(first.second - 0.08 * first.first, std::max(begins, first.second - prefix[first.first] * rate * 1.6));
                for (int k = 0; k < first.first; ++k) times[k] = begin + (first.second - begin) * prefix[k] / prefix[first.first];
            }
            for (int n = 0; n + 1 < marks.size(); ++n) {
                const auto a = marks[n], b = marks[n + 1];
                for (int k = a.first; k < b.first; ++k) times[k] = a.second + (b.second - a.second) * (prefix[k] - prefix[a.first]) / std::max(0.1, prefix[b.first] - prefix[a.first]);
            }
            for (int k = last.first; k < r.size(); ++k) times[k] = last.second + (prefix[k] - prefix[last.first]) * rate * tail;
            ends[i] = times.last() + (weights.last() + hold) * rate;
        }
        for (int k = 1; k < times.size(); ++k) times[k] = std::max(times[k], times[k - 1] + 0.03);
        plan[i] = times;
        starts[i] = times[0];
    }
    for (int i = 1; i < starts.size(); ++i) starts[i] = std::max(starts[i], starts[i - 1]);
    for (auto it = ranges.cbegin(); it != ranges.cend(); ++it) {
        const int i = it.key();
        const Range r = it.value();
        const double next = i + 1 < starts.size() ? starts[i + 1] : std::max(duration, starts[i] + 12);
        const double close = next > starts[i] ? next : inf;
        QVector<double> times = plan[i];
        // Late words never spill into the next line.
        const double limit = close - 0.05, end = times.last();
        if (end > limit && limit > starts[i] && end > starts[i])
            for (double& t : times) t = starts[i] + (t - starts[i]) * (limit - starts[i]) / (end - starts[i]);
        times[0] = std::max(0.0, starts[i]);
        for (int k = 1; k < times.size(); ++k) times[k] = std::max(times[k], times[k - 1]);
        const double natural = ends.contains(i) ? ends[i] : times[0] + span(lines[i].text, std::isfinite(close) ? close - times[0] : 12, speed);
        Line line{times[0], lines[i].text, {}};
        for (int k = 0; k < times.size(); ++k) line.cues.append({times[k], words[r.from + k].fraction});
        line.cues.append({std::min(close, std::max(times.last() + 0.12, natural)), 1});
        out[i] = line;
    }
    for (int i = 0; i < out.size(); ++i) if (!ranges.contains(i)) out[i].time = std::max(0.0, starts[i]);
    return out;
}
}

namespace Align {
static const double unsure = 0.25;
double median(QVector<double> v) {
    if (v.isEmpty()) return 0;
    std::sort(v.begin(), v.end());
    const int n = v.size();
    return n % 2 ? v[n / 2] : (v[n / 2 - 1] + v[n / 2]) / 2;
}
double likeness(const QString& a, const QString& b) {
    if (a == b) return 1;
    if (a.size() < 3 || b.size() < 3) return 0;
    QVector<int> row(b.size() + 1);
    for (int j = 0; j <= b.size(); ++j) row[j] = j;
    for (int i = 1; i <= a.size(); ++i) {
        int diagonal = row[0];
        row[0] = i;
        for (int j = 1; j <= b.size(); ++j) {
            const int cost = std::min({row[j] + 1, row[j - 1] + 1, diagonal + (a[i - 1] == b[j - 1] ? 0 : 1)});
            diagonal = row[j];
            row[j] = cost;
        }
    }
    const double score = 1 - double(row[b.size()]) / std::max(a.size(), b.size());
    return score >= 0.6 ? score * 0.8 : 0;
}
std::optional<Match> match(const QVector<Heard>& heard, const QVector<Word>& words, std::optional<double> near) {
    if (heard.size() < 4) return std::nullopt;
    const double reach = near ? 2.5 : 14, center = near.value_or(0);
    const double low = heard.first().start - center - reach - 1, high = heard.last().start - center + reach + 1;
    QVector<int> slice;
    for (int n = 0; n < words.size(); ++n) if (words[n].time >= low && words[n].time <= high) slice.append(n);
    if (slice.size() < 4) return std::nullopt;

    // Each likely pair votes for an offset. Common words vote less.
    struct Vote { double offset, weight; int heard; };
    QVector<Vote> votes;
    for (int h = 0; h < heard.size(); ++h) {
        QVector<int> pairs;
        for (int n : slice) if (words[n].key == heard[h].key && std::abs(heard[h].start - words[n].time - center) <= reach) pairs.append(n);
        for (int n : pairs) votes.append({heard[h].start - words[n].time, std::min(1.0, heard[h].key.size() / 4.0) / std::sqrt(double(pairs.size())), h});
    }
    double best = 0, offset = center;
    for (const Vote& c : votes) {
        QMap<int, double> backing;
        for (const Vote& v : votes) if (std::abs(v.offset - c.offset) < 0.45) backing[v.heard] = std::max(backing.value(v.heard, 0), v.weight * (1 - std::abs(v.offset - c.offset)));
        double score = -std::abs(c.offset - center) * 0.04;
        for (double b : backing) score += b;
        if (score > best) { best = score; offset = c.offset; }
    }
    if (best < (near ? 1.2 : 2.2 + std::abs(offset) * 0.1)) return std::nullopt;

    // In-order matching, close to where each word is expected.
    const int m = heard.size(), n = slice.size();
    QVector<double> table((m + 1) * (n + 1), 0);
    QVector<char> step((m + 1) * (n + 1), 0);
    for (int i = 1; i <= m; ++i) for (int j = 1; j <= n; ++j) {
        const int here = i * (n + 1) + j;
        const Word& word = words[slice[j - 1]];
        double value = table[here - (n + 1)];
        char move = 1;
        if (table[here - 1] > value) { value = table[here - 1]; move = 2; }
        const double drift = std::abs(heard[i - 1].start - word.time - offset);
        if (drift < 1.8) {
            const double alike = likeness(heard[i - 1].key, word.key);
            if (alike > 0) {
                const double gain = table[here - (n + 1) - 1] + alike - drift * 0.35;
                if (gain > value) { value = gain; move = 3; }
            }
        }
        table[here] = value;
        step[here] = move;
    }
    struct Pair { int heard, word; double offset; };
    QVector<Pair> pairs;
    for (int i = m, j = n; i > 0 && j > 0;) {
        switch (step[i * (n + 1) + j]) {
        case 3: pairs.append({i - 1, slice[j - 1], heard[i - 1].start - words[slice[j - 1]].time}); --i; --j; break;
        case 2: --j; break;
        default: --i;
        }
    }
    std::reverse(pairs.begin(), pairs.end());
    if (pairs.size() < 4 || pairs.size() * 10 < m * 3) return std::nullopt;
    QVector<double> offsets;
    QSet<int> taken;
    for (const Pair& p : pairs) { offsets.append(p.offset); taken.insert(p.word); }
    const double middle = median(offsets);
    Match result;
    result.offset = middle;
    for (int k = 0; k < pairs.size(); ++k) {
        // "Baby, baby": when only one was heard, it may be either. Take it only
        // if it fits its own place clearly better than the place of its twin.
        const Pair& pair = pairs[k];
        QVector<double> around;
        for (int q = std::max(0, k - 3); q <= std::min(int(pairs.size()) - 1, k + 3); ++q) if (q != k) around.append(pairs[q].offset);
        const double local = around.size() >= 2 ? median(around) : middle;
        const double own = std::abs(pair.offset - local), start = heard[pair.heard].start;
        bool rival = false;
        for (int q = std::max(0, pair.word - 6); q <= std::min(int(words.size()) - 1, pair.word + 6); ++q)
            if (q != pair.word && !taken.contains(q) && words[q].key == words[pair.word].key && std::abs(start - words[q].time - local) < own + unsure) rival = true;
        if (rival) continue;
        // Keep a word when its neighbours agree. A lone match far from its place is a coincidence.
        bool beside = false;
        for (int q : {k - 1, k + 1}) if (q >= 0 && q < pairs.size() && std::abs(pairs[q].word - pair.word) <= 2 && std::abs(pairs[q].offset - pair.offset) < 0.6) beside = true;
        if (beside || std::abs(pair.offset - middle) < 0.35) result.words[pair.word] = start;
    }
    if (result.words.size() < 4) return std::nullopt;
    return result;
}
}

namespace HandTimed {
static std::optional<double> seconds(const QString& s) {
    if (s.isEmpty()) return std::nullopt;
    double total = 0;
    for (QString part : s.split(':', Qt::SkipEmptyParts)) {
        bool ok = false;
        const double v = part.remove('s').toDouble(&ok);
        if (!ok) return std::nullopt;
        total = total * 60 + v;
    }
    return total;
}
Lines parse(const QByteArray& data) {
    QXmlStreamReader xml(data);
    xml.setNamespaceProcessing(false);
    Lines lines;
    QString text;
    QVector<QPair<int, double>> marks;
    double end = 0;
    bool inside = false;
    int skip = 0;
    std::optional<double> spanEnd;
    while (!xml.atEnd()) {
        const auto kind = xml.readNext();
        if (kind == QXmlStreamReader::StartElement) {
            const QString name = xml.qualifiedName().toString();
            const auto a = xml.attributes();
            if (skip > 0) { ++skip; continue; }
            if (name == "p") { text.clear(); marks.clear(); end = 0; inside = true; }
            else if (name == "span" && inside) {
                if (a.hasAttribute("ttm:role")) { skip = 1; continue; }
                // The start belongs to the first letter that follows.
                if (auto t = seconds(a.value("begin").toString())) marks.append({Text::count(text), *t});
                spanEnd = seconds(a.value("end").toString());
            } else if (inside) skip = 1;
        } else if (kind == QXmlStreamReader::Characters) {
            if (inside && !skip) text += xml.text().toString().replace('\n', ' ');
        } else if (kind == QXmlStreamReader::EndElement) {
            const QString name = xml.qualifiedName().toString();
            if (skip > 0) { --skip; continue; }
            if (name == "span" && spanEnd) { end = std::max(end, *spanEnd); spanEnd.reset(); }
            if (name != "p" || !inside) continue;
            inside = false;
            const QString clean = text.trimmed();
            if (marks.isEmpty() || clean.isEmpty()) continue;
            int lead = 0;
            while (lead < text.size() && text[lead] == ' ') ++lead;
            const double count = Text::count(clean);
            Line line{marks[0].second, clean, {}};
            for (const auto& [place, time] : marks)
                if (time >= (line.cues.isEmpty() ? 0 : line.cues.last().time)) line.cues.append({time, std::min(1.0, std::max(0, place - lead) / count)});
            if (end > (line.cues.isEmpty() ? 0 : line.cues.last().time)) line.cues.append({end, 1});
            lines.append(line);
        }
    }
    if (xml.hasError()) return {};
    std::stable_sort(lines.begin(), lines.end(), [](const Line& a, const Line& b) { return a.time < b.time; });
    return lines;
}
bool fits(const Lines& timed, const Lines& lines, double duration) {
    if (timed.size() < 6 || (duration > 0 && timed.last().time >= duration)) return false;
    if (lines.isEmpty()) return duration > 0 && timed.last().time > duration * 0.5;
    // Spelling and line breaks differ between sources, so compare word by word,
    // near the start and near the end. A different edit drifts apart by then.
    const auto a = WordTimes::words(timed, duration), b = WordTimes::words(lines, duration);
    const int size = std::min(80, int(a.size()) / 3);
    QVector<double> offsets;
    for (const auto& part : {a.mid(0, size), a.mid(a.size() - size)}) {
        QVector<Heard> heard;
        for (const Word& w : part) heard.append({w.key, w.time, w.time + 0.2, 1});
        const auto match = Align::match(heard, b, 0.0);
        if (match && match->words.size() * 2 >= part.size()) offsets.append(match->offset);
    }
    return offsets.size() == 2 && std::abs(offsets[0]) < 1.2 && std::abs(offsets[1]) < 1.2 && std::abs(offsets[0] - offsets[1]) < 0.8;
}
}

std::optional<double> TempoMeter::add(double level) {
    energy.append(std::max(0.0, level - last));
    last = level;
    if (++ticks % 100 || energy.size() < 400) return std::nullopt;
    if (energy.size() > 800) energy.remove(0, energy.size() - 800);
    double best = 0.20;
    int winner = 0;
    for (int lag = 32; lag <= 85; ++lag) {
        double dot = 0, x = 0, y = 0;
        for (int i = lag; i < energy.size(); ++i) { const double a = energy[i], b = energy[i - lag]; dot += a * b; x += a * a; y += b * b; }
        const double strength = dot / std::sqrt(std::max(1e-10, x * y)) * (1 - std::abs(50.0 - lag) * 0.002);
        if (strength > best) { best = strength; winner = lag; }
    }
    if (!winner) return std::nullopt;
    return std::round(6000.0 / winner);
}
