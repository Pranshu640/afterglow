#include "stage.h"
#include "../player.h"
#include <QSet>
#include <cmath>

double curve(double x1, double y1, double x2, double y2, double t) {
    t = std::clamp(t, 0.0, 1.0);
    auto at = [](double a, double b, double u) { return ((1 - u) * (1 - u) * 3 * a + (1 - u) * 3 * u * b + u * u) * u; };
    double lo = 0, hi = 1, u = t;
    for (int i = 0; i < 20; ++i) { u = (lo + hi) / 2; if (at(x1, x2, u) < t) lo = u; else hi = u; }
    return at(y1, y2, u);
}
static double leave(double t) { return curve(0.55, 0, 0.9, 0.45, t); }        // slow, then gone
static double travel(double t) { return curve(0.32, 0, 0.08, 1, t); }         // a quick start and a long, soft landing
static double steps(double t, std::initializer_list<QPair<double, double>> points) {
    QPair<double, double> a = *points.begin();
    for (const auto& b : points) { if (t < b.first) return a.second + (b.second - a.second) * (t - a.first) / std::max(1e-6, b.first - a.first); a = b; }
    return a.second;
}
static double sign(double v) { return v > 0 ? 1 : v < 0 ? -1 : 0; }
// The soft picture leads and the sharp one takes over, like a lens finding focus.
static double crisp(double f) { const double t = std::clamp((f - 0.25) / 0.7, 0.0, 1.0); return t * t * (3 - 2 * t); }
static double haze(double f) { const double t = std::clamp((f - 0.55) / 0.45, 0.0, 1.0); return 1 - t * t; }

QPointF Scene::star(int k) const {
    static const double p[13][2] = {{0.11, 0.48}, {0.21, 0.26}, {0.30, 0.58}, {0.425, 0.40}, {0.51, 0.68}, {0.667, 0.62}, {0.80, 0.79}, {0.88, 0.43}, {0.71, 0.23}, {0.565, 0.34}, {0.396, 0.17}, {0.33, 0.79}, {0.155, 0.74}};
    const auto& q = p[k % 13];
    return {(k / 13 % 2 ? 1 - q[0] : q[0]) * w, q[1] * h};
}

// MARK: Actor

static void list(const Pose& p, double* v) { const double all[8] = {p.x, p.y, p.wide, p.tall, p.lean, p.turn, p.alpha, p.focus}; std::copy(all, all + 8, v); }
void Actor::set(const Pose& p) { double v[8]; list(p, v); for (int i = 0; i < 8; ++i) part[i] = Spring(v[i]); z = p.z; }
void Actor::go(const Pose& p, double rate, double now, double delay) {
    double v[8];
    list(p, v);
    bool same = p.z == z;
    for (int i = 0; i < 8; ++i) same = same && v[i] == part[i].to;
    if (same) return;
    z = p.z;
    // Light answers first, then the move, then the shape.
    static const double pace[8] = {1, 1, 0.92, 0.92, 0.92, 0.92, 1.35, 1.1};
    for (int i = 0; i < 8; ++i) part[i].go(v[i], rate * pace[i], now, delay);
}
Pose Actor::pose(double now) const {
    double v[8];
    for (int i = 0; i < 8; ++i) v[i] = part[i].at(now).value;
    return {v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7], z};
}
double Actor::rests(double now) const {
    static const double size[8] = {0.05, 0.05, 0.0005, 0.0005, 0.0005, 0.0002, 0.004, 0.004};
    double end = std::max(now, tinted + 0.24);
    for (int i = 0; i < 8; ++i) end = std::max(end, part[i].ends(size[i]));
    return end;
}
void Actor::tint(const QColor& c, double now) {
    if (c == to) return;
    if (!to.isValid()) { from = to = c; return; }
    from = blend(from, to, std::clamp((now - tinted) / 0.24, 0.0, 1.0));
    to = c;
    tinted = now;
}

// MARK: Flight: where words go

Flight::Shape Flight::shape() const {
    if (mode == "Fisheye") return {false, 5.0, 1};
    if (mode == "Poster") return {true, 4.2, 4};
    if (mode == "Video") return {true, 6.4, 3};
    return {false, 6.2, 3};
}
// The size of the letters in a row at its biggest.
double Flight::size(const Scene& s, int r) const {
    const Row& row = rows.rows[r];
    const double w = s.w, h = std::min(s.h, s.w * 0.62);
    if (mode == "Fisheye") return std::min(h * 0.27, w * 0.80 / row.width);
    const Range p = rows.pages[page(r)];
    if (mode == "Poster") return std::min(h * (p.size() > 3 ? 0.235 : 0.28), w * 0.66 / row.width);
    // One size for the page, set by its longest row.
    double longest = 0;
    for (int q = p.from; q < p.to; ++q) longest = std::max(longest, rows.rows[q].width);
    return std::min(h * (mode == "Video" ? 0.17 : 0.195) * (p.size() == 1 ? 1.2 : 1), w * 0.80 / longest);
}
static QPair<double, double> edges(const Row& row, int i) {
    const double half = row.width / 2;
    return {(row.centers[i] - row.widths[i] / 2) / half, (row.centers[i] + row.widths[i] / 2) / half};
}
WordSpec Flight::spec(const Scene& s, int k) const {
    const WordCue& cue = s.score->words[k];
    WordSpec out;
    out.text = cue.text;
    out.scale = density;
    if (mode == "Rush") {
        // Held words lean forward. Everything else stays upright.
        out.size = std::min(s.h, s.w * 0.62) * 0.235;
        out.maxWidth = s.w * 0.66;
        out.face = cue.end - cue.start >= 0.55 ? WordSpec::HeavyItalic : WordSpec::Heavy;
        out.smear = !s.reduced;
        return out;
    }
    const int r = rows.rowOf[k];
    const Row& row = rows.rows[r];
    const int i = k - row.words.from;
    out.size = size(s, r);
    if (mode == "Fisheye") {
        const auto [lo, hi] = edges(row, i);
        out.bulge = !s.reduced;
        out.lo = lo; out.hi = hi;
    } else if (mode == "Poster") {
        out.text = cue.text.toUpper();
        out.maxWidth = row.widths[i] * out.size * 1.06;
        if ((r - rows.pages[page(r)].from) % 2) out.face = WordSpec::Serif;
    } else if (mode == "Video") out.text = cue.text.toUpper();
    return out;
}
QColor Flight::ink(const Scene& s, int k, bool hot) const {
    if (mode == "Poster") return hot ? s.inks[(rows.rowOf[k] - rows.pages[page(rows.rowOf[k])].from) % 2] : QColor(Qt::white);
    if (mode == "Video") return hot ? s.inks[0] : QColor(Qt::white);
    return s.inks[0];
}
Range Flight::visible(const Scene& s) const {
    if (mode == "Rush") return s.score->visible(s.i, 0, 3);
    const int r = rows.rowOf[s.i];
    if (mode == "Fisheye") return {rows.rows[std::max(0, r - 1)].words.from, rows.rows[std::min(int(rows.rows.size()) - 1, r + 1)].words.to};
    const int p = page(r);
    // Bloom keeps the page before in the background. The others start clean.
    const int first = mode == "Bloom" && p > 0 ? p - 1 : p;
    return {rows.rows[rows.pages[first].from].words.from, s.i + 1};
}
Pose Flight::pose(const Scene& s, int k) const {
    Pose p = place(s, k);
    // The word being sung is a touch larger, but stays on its baseline.
    if (mode != "Rush" && k == s.i) p.y -= (p.tall - 1) * 0.355 * size(s, rows.rowOf[k]);
    return p;
}
Pose Flight::place(const Scene& s, int k) const {
    const int step = k - s.i;
    const double w = s.w, full = s.h, h = std::min(s.h, s.w * 0.62);
    Pose p;
    if (mode == "Rush") {
        const int i = std::clamp(step + 1, 0, 4);
        const double z = std::array{1.95, 1.0, 0.47, 0.25, 0.14}[i], y = std::array{1.26, 0.63, 0.405, 0.285, 0.215}[i], x = std::array{-0.03, 0.055, -0.06, 0.035, -0.045, 0.06}[k % 6];
        p.x = w * (0.5 + x * z); p.y = full * y; p.wide = p.tall = z;
        p.alpha = std::array{0.0, 1.0, 0.80, 0.52, 0.28}[i];
        p.focus = std::array{1.0, 1.0, 1.0, 0.85, 0.7}[i];
        p.z = 4 - i;
        return p;
    }
    const int r = rows.rowOf[k];
    const Row& row = rows.rows[r];
    const double em = size(s, r);
    const int i = k - row.words.from;
    const bool hot = step == 0;
    if (mode == "Fisheye") {
        // Rows sit on a drum. The one being sung faces you.
        const int d = r - rows.rowOf[s.i];
        const auto [lo, hi] = edges(row, i);
        const double half = row.width * em / 2, x = s.reduced ? row.centers[i] * em : WordArt::bend((lo + hi) / 2) * half;
        if (!d) {
            p.x = w / 2 + x; p.y = full / 2;
            p.wide = p.tall = hot && !s.reduced ? 1.045 : 1;
            p.alpha = step > 0 ? 0.30 : 1;
            p.z = hot ? 3 : 2;
            return p;
        }
        const bool close = std::abs(d) == 1;
        const double side = sign(d), small = std::min(h * (close ? 0.150 : 0.09), w * 0.62 / row.width) / em;
        p.x = w / 2 + x * small; p.y = full / 2 + side * h * (close ? 0.225 : 0.31);
        p.wide = small; p.tall = small * 0.76; p.lean = s.reduced ? 0 : side * 0.12 * small;
        p.alpha = close ? 0.55 : 0; p.focus = close ? 0.9 : 0.2;
        return p;
    }
    const int mine = page(r);
    const Range pages = rows.pages[mine];
    const bool old = mine != page(rows.rowOf[s.i]);
    // Stack the rows of the page around its middle.
    const double gap = mode == "Poster" ? 0.93 : mode == "Video" ? 1.02 : 1.08;
    double total = 0, above = 0;
    for (int q = pages.from; q < pages.to; ++q) { const double tall = size(s, q) * gap; total += tall; if (q < r) above += tall; if (q == r) above += tall / 2; }
    const double y = above - total / 2, x = row.centers[i] * em;
    p.x = w / 2 + x;
    p.y = full / 2 + y;
    p.z = hot ? 2 : 1;
    if (mode == "Poster") {
        p.turn = s.reduced ? 0 : std::array{-0.022, 0.018, -0.016, 0.022}[(r - pages.from) % 4];
        p.y += x * p.turn;
        p.wide = p.tall = hot ? 1.03 : 1;
        p.alpha = hot ? 1 : 0.80;
    } else if (mode == "Video") p.wide = p.tall = hot ? 1.05 : 1;
    else if (old) {
        const double small = 0.42;
        // Keep clear of the page being sung, however tall the two are.
        double now = 0;
        const Range front = rows.pages[page(rows.rowOf[s.i])];
        for (int q = front.from; q < front.to; ++q) now += size(s, q) * gap;
        const double rise = std::max(h * 0.37, now / 2 - h * 0.05 + total * small / 2 + h * 0.012);
        p.x = w / 2 + x * small; p.y = full / 2 - rise + y * small;
        p.wide = p.tall = small; p.alpha = 0.30; p.focus = 0.7; p.z = 0;
    } else {
        // A word lands a touch large and settles when the next one arrives.
        p.y += h * 0.05;
        p.wide = p.tall = hot ? 1.07 : 1;
        p.alpha = hot ? 1 : 0.90;
    }
    return p;
}
Pose Flight::entrance(Pose p, const Scene& s, int k) const {
    p.alpha = p.focus = 0;
    if (mode == "Fisheye") p.y += s.h * 0.085 * sign(rows.rowOf[k] - rows.rowOf[s.i]);
    else if (mode == "Rush") { p.y -= s.h * 0.03; p.wide *= 0.6; p.tall *= 0.6; }
    else {
        // From just below, small and out of focus.
        p.y += size(s, rows.rowOf[k]) * (mode == "Poster" ? 0.22 : 0.42);
        p.wide *= 0.80; p.tall *= 0.80;
    }
    return p;
}

// MARK: Flight: changes

void Flight::update(const Scene& s, const QString& style, double now, double scale) {
    const bool rebuilt = w != s.w || h != s.h || style != mode || inks != s.inks || reduced != s.reduced || density != scale || count != s.score->words.size();
    const bool live = s.speed > 0 && !s.reduced;
    if (!rebuilt && prior == s.i && live == moving) return;
    // A seek far away starts a new scene. Anything closer is a move.
    const bool near = !rebuilt && prior >= 0 && std::abs(s.i - prior) <= 8, same = !rebuilt && prior == s.i;
    if (style != mode || count != s.score->words.size()) {
        mode = style;
        const Shape f = shape();
        rows = Rows(*s.score, f.caps, f.widest, f.tallest, WordArt::width);
        count = s.score->words.size();
    }
    if (live != moving) sway.go(live ? 1 : 0, 3, now);
    w = s.w; h = s.h; inks = s.inks; reduced = s.reduced; density = scale; prior = s.i; moving = live;
    // Pausing or resuming on the same word changes nothing on screen.
    if (same) return;
    const bool animate = near && live;
    if (!animate) { cast.clear(); leaving.clear(); }
    const Range range = visible(s);
    const double span = s.i + 1 < s.score->words.size() ? s.score->words[s.i + 1].start - s.current().start : 0.5, speed = std::max(0.1, s.speed);
    // Fast singing asks for quicker moves, but they always overlap.
    const double rate = std::min(27.0, std::max(mode == "Rush" ? 17.0 : mode == "Fisheye" ? 15.0 : 19.0, 3.6 / std::max(0.05, span))) * speed;
    // Start from the moment the word was due, not from the frame that noticed.
    const double start = now - s.late;
    for (auto it = cast.begin(); it != cast.end();) {
        if (range.has(it->first)) { ++it; continue; }
        exit(it->second, it->first, s, rate, start);
        it = cast.erase(it);
    }
    for (int k = range.from; k < range.to; ++k) {
        const bool hot = k == s.i;
        const Pose goal = pose(s, k);
        auto it = cast.find(k);
        if (it != cast.end()) {
            it->second.tint(ink(s, k, hot), start);
            // A whole page moving away takes its time.
            const bool slow = mode == "Bloom" && page(rows.rowOf[k]) != page(rows.rowOf[s.i]);
            it->second.go(goal, slow ? std::min(rate, 12 * speed) : rate, start);
            continue;
        }
        Actor a;
        a.art = WordArt::get(spec(s, k));
        if (!a.art) continue;
        a.tint(ink(s, k, hot), start);
        a.set(animate ? entrance(goal, s, k) : goal);
        // Words that arrive as a row follow each other in.
        if (animate) a.go(goal, rate, start, mode == "Fisheye" ? (k - rows.rows[rows.rowOf[k]].words.from) * 0.018 / speed : 0);
        cast.emplace(k, std::move(a));
    }
    QVector<WordSpec> ahead;
    for (int k = s.i; k < std::min(s.i + (mode == "Fisheye" ? 14 : 9), int(s.score->words.size())); ++k) ahead.append(spec(s, k));
    WordArt::warm(ahead);
}
void Flight::exit(Actor a, int k, const Scene& s, double rate, double now) {
    if (mode == "Rush") {
        a.flying = true;
        a.begin = a.pose(now);
        a.end = pose(s, k);
        a.left = now;
        a.length = std::min(0.24 / std::max(0.1, s.speed), 4.2 / rate);
    } else {
        Pose goal = a.pose(now);
        if (mode == "Fisheye") goal = pose(s, k);
        else if (mode == "Bloom") goal.y -= s.h * 0.06;
        else { goal.wide *= 1.04; goal.tall *= 1.04; }
        goal.alpha = goal.focus = goal.z = 0;
        a.go(goal, rate * (mode == "Fisheye" ? 1 : 1.25), now);
    }
    leaving.push_back(std::move(a));
}
static QTransform transform(const Pose& p) {
    const double c = std::cos(p.turn), s = std::sin(p.turn);
    return QTransform(p.wide * c, p.wide * s, p.lean * c - p.tall * s, p.lean * s + p.tall * c, p.x, p.y);
}
bool Flight::draw(Canvas& c, double now) {
    // The whole stage floats a little, so a long note is never a frozen frame.
    const double drift = std::clamp(sway.at(now).value, 0.0, 1.0);
    if (swayed >= 0) phase += std::min(0.1, now - swayed);
    swayed = now;
    const double a = phase * 2 * M_PI / 7.4, breath = 1 + 0.006 * (1 - std::cos(phase * 2 * M_PI / 5.2)) * drift;
    c.base = QTransform::fromTranslate(-w / 2, -h / 2) * QTransform::fromScale(breath, breath)
        * QTransform::fromTranslate(w / 2 + w * 0.0035 * std::sin(a) * drift, h / 2 - h * 0.007 * std::sin(a + 0.35) * drift);
    std::erase_if(leaving, [now](const Actor& a) { return a.flying ? now - a.left >= a.length : now >= a.part[6].ends(0.004); });
    std::vector<const Actor*> order;
    for (const auto& a : leaving) order.push_back(&a);
    for (const auto& [k, a] : cast) order.push_back(&a);
    std::stable_sort(order.begin(), order.end(), [](const Actor* a, const Actor* b) { return (a->flying ? 5 : a->z) < (b->flying ? 5 : b->z); });
    double end = 0;
    for (const Actor* a : order) {
        const QColor tone = blend(a->from, a->to, std::clamp((now - a->tinted) / 0.24, 0.0, 1.0));
        if (a->flying) {
            const double t = std::clamp((now - a->left) / a->length, 0.0, 1.0), e = leave(t);
            auto mix = [e](double x, double y) { return x + (y - x) * e; };
            Pose p = a->begin;
            p.x = mix(a->begin.x, a->end.x); p.y = mix(a->begin.y, a->end.y); p.wide = mix(a->begin.wide, a->end.wide); p.tall = mix(a->begin.tall, a->end.tall);
            const double alpha = a->begin.alpha + (1 - a->begin.alpha) * travel(t);
            const double still = steps(t, {{0, 1}, {0.3, 1}, {0.75, 0}, {1, 0}}), streak = steps(t, {{0, 0}, {0.12, 0}, {0.5, 1}, {0.8, 0.75}, {1, 0}});
            const QTransform m = transform(p);
            a->art->draw(c, m, Ink(tone, alpha), still, 0);
            if (a->art->smear && streak > 0) {
                const double w = a->art->smearSize.width() / 2, h = a->art->smearSize.height() / 2;
                const QPointF q[4] = {m.map(QPointF(-w, -h)), m.map(QPointF(w, -h)), m.map(QPointF(-w, h)), m.map(QPointF(w, h))};
                const Ink i(tone, alpha * streak), all[4] = {i, i, i, i};
                c.quad(a->art->smear, q, {0, 0, 1, 1}, all);
            }
            end = now + 1;
            continue;
        }
        const Pose p = a->pose(now);
        end = std::max(end, a->rests(now));
        const double alpha = std::clamp(p.alpha, 0.0, 1.0);
        if (alpha < 0.003) continue;
        const QTransform m = transform(p);
        if (mode == "Video") {
            // A dark edge keeps the words readable over any picture.
            Pose under = p;
            under.y += a->art->em * 0.02;
            const Ink dark = Ink::black(alpha * 0.8);
            for (int n = 0; n < 2; ++n) {
                const double w = a->art->softSize.width() / 2, h = a->art->softSize.height() / 2;
                const QTransform u = transform(under);
                const QPointF q[4] = {u.map(QPointF(-w, -h)), u.map(QPointF(w, -h)), u.map(QPointF(-w, h)), u.map(QPointF(w, h))};
                const Ink all[4] = {dark, dark, dark, dark};
                c.quad(a->art->soft, q, {0, 0, 1, 1}, all);
            }
        }
        a->art->draw(c, m, Ink(tone, alpha), crisp(p.focus), haze(p.focus));
    }
    c.base = {};
    return moving || end > now || sway.ends(0.002) > now;
}

// MARK: Constellation

void Constellation::update(const Scene& s, double now, double scale) {
    const int first = s.sky().from;
    const QColor gold = s.inks[0];
    const bool rebuild = tone != gold || w != s.w || h != s.h || region != first || int(nodes.size()) != s.sky().size();
    if (!rebuild && active == s.i) return;
    const bool flow = active + 1 == s.i && active >= 0 && s.speed > 0 && !s.reduced, animate = flow && !rebuild;
    const double start = now - s.late, span = s.i + 1 < s.score->words.size() ? s.score->words[s.i + 1].start - s.current().start : 0.5;
    // The same length of move as on the Mac, as the pace of a spring.
    const double rate = 6.2 / (std::min(0.44, std::max(0.24, span * 0.9)) / std::max(0.1, s.speed));
    if (rebuild) {
        // The finished constellation clears quickly while the next one starts.
        fading = region >= 0 && flow && tone == gold && w == s.w ? nodes : std::vector<Node>();
        fadeStart = start;
        nodes.clear();
        tone = gold; w = s.w; h = s.h; region = first; unit = s.unit();
        for (int k = first; k < s.sky().to; ++k) {
            Node n;
            WordSpec spec;
            spec.text = s.score->words[k].text;
            spec.size = std::min(55 * unit, w * 0.21 / std::max(0.01, WordArt::advanceOf(spec.text, WordSpec::Heavy, 1)));
            spec.scale = scale;
            spec.face = WordSpec::SemiBold;
            n.art = WordArt::get(spec);
            n.at = s.star(k);
            n.joined = k > first;
            if (n.joined) n.before = s.star(k - 1);
            n.unit = unit;
            nodes.push_back(n);
        }
        QVector<WordSpec> ahead;
        for (int k = s.sky().to; k < std::min(s.sky().to + 13, int(s.score->words.size())); ++k) {
            WordSpec spec;
            spec.text = s.score->words[k].text;
            spec.size = std::min(55 * unit, w * 0.21 / std::max(0.01, WordArt::advanceOf(spec.text, WordSpec::Heavy, 1)));
            spec.scale = scale; spec.face = WordSpec::SemiBold;
            ahead.append(spec);
        }
        WordArt::warm(ahead);
    }
    for (int k = first; k < s.sky().to; ++k) {
        Node& n = nodes[size_t(k - first)];
        const bool hot = k == s.i, seen = k <= s.i;
        const double em = n.art ? n.art->em : 1, tall = em * 1.21, small = std::min(1.0, 23 * unit / tall), side = k % 3 == 0 ? 1 : -1;
        const double y = n.at.y() + side * (hot ? 20 * unit + tall * 0.48 : 21 * unit);
        const double goal[7] = {n.at.x(), y, hot ? 1 : small, hot ? 1 : seen ? 0.72 : 0, hot ? 1 : 0.38, seen ? 1.0 : 0, seen ? 1.0 : 0};
        Spring* part[7] = {&n.x, &n.y, &n.size, &n.alpha, &n.star, &n.glow, &n.edge};
        if (animate && (hot || k == active)) {
            if (hot) { n.x = Spring(goal[0]); n.y = Spring(y + 12 * unit); n.size = Spring(0.74); n.alpha = Spring(0); n.star = Spring(0.1); n.glow = Spring(0); n.edge = Spring(0); }
            for (int i = 0; i < 7; ++i) part[i]->go(goal[i], rate * (i == 3 || i == 5 ? 1.6 : 1), start);
        } else if (!animate) for (int i = 0; i < 7; ++i) *part[i] = Spring(goal[i]);
        for (Spring* p : part) until = std::max(until, p->ends(0.004));
        if (rebuild && flow && hot) {
            n.y = Spring(y + 12 * unit); n.size = Spring(0.74); n.alpha = Spring(0); n.star = Spring(0.1); n.glow = Spring(0);
            n.y.go(y, rate, start); n.size.go(1, rate, start); n.alpha.go(1, rate * 1.6, start); n.star.go(1, rate, start); n.glow.go(1, rate * 1.6, start);
            until = std::max(until, n.y.ends(0.05));
        }
    }
    active = s.i;
}
void Constellation::paint(Canvas& c, const Node& n, double now, double fade) const {
    const double edge = n.edge.at(now).value, glow = std::clamp(n.glow.at(now).value, 0.0, 1.0) * fade, size = n.star.at(now).value, r = 19 * n.unit * size;
    if (n.joined && edge > 0.001) {
        const QPointF a = n.before, b = a + (n.at - a) * edge, d = b - a;
        const double len = std::max(0.001, std::hypot(d.x(), d.y())), wide = 1.25 * n.unit / 2 + 0.5 / c.ratio;
        const QPointF side(-d.y() / len * wide, d.x() / len * wide);
        const Ink on(tone, 0.65 * fade), off = on.faded(0);
        const QPointF up[4] = {a + side, b + side, a, b}, down[4] = {a, b, a - side, b - side};
        const Ink one[4] = {off, off, on, on}, two[4] = {on, on, off, off};
        c.quad(Canvas::white(), up, {0, 0, 1, 1}, one);
        c.quad(Canvas::white(), down, {0, 0, 1, 1}, two);
    }
    if (glow > 0.003) {
        const double halo = 26 * n.unit * (0.55 + 0.45 * size);
        c.image(Canvas::glow(), QRectF(n.at.x() - halo, n.at.y() - halo, halo * 2, halo * 2), Ink(tone, 0.55 * glow));
        // A four-pointed star with sides that curve to the middle.
        std::vector<Canvas::Vertex> points;
        std::vector<int> order;
        const Ink ink(tone, glow), off = ink.faded(0);
        auto add = [&](QPointF p, const Ink& i) { points.push_back({float(p.x()), float(p.y()), 0.5f, 0.5f, i.r, i.g, i.b, i.a}); };
        add(n.at, ink);
        const QPointF tips[4] = {{0, -r}, {r, 0}, {0, r}, {-r, 0}};
        const int steps = 9;
        for (int q = 0; q < 4; ++q) for (int i = 0; i < steps; ++i) {
            const double t = double(i) / steps;
            const QPointF p = tips[q] * (1 - t) * (1 - t) + tips[(q + 1) % 4] * t * t;
            add(n.at + p, ink);
            add(n.at + p * (1 + 0.9 / c.ratio / std::max(1.0, std::hypot(p.x(), p.y()))), off);
        }
        const int all = 4 * steps;
        for (int i = 0; i < all; ++i) { const int a = 1 + 2 * i, b = 1 + 2 * ((i + 1) % all); for (int v : {0, a, b, a, a + 1, b, b, a + 1, b + 1}) order.push_back(v); }
        c.triangles({}, points, order);
    }
    const double alpha = std::clamp(n.alpha.at(now).value, 0.0, 1.0) * fade, z = n.size.at(now).value;
    if (n.art && alpha > 0.003) n.art->draw(c, QTransform(z, 0, 0, z, n.x.at(now).value, n.y.at(now).value), Ink(tone, alpha), 1, 0);
}
bool Constellation::draw(Canvas& c, double now) {
    const Ink dust = Ink::white(0.27);
    for (int i = 1; i <= 150; ++i) {
        const double x = (std::sin(i * 7.83) + 1) * 0.5 * w, y = (std::cos(i * 13.22) + 1) * 0.5 * h, side = i % 6 == 0 ? 2.1 : 1.15;
        c.image(Canvas::glow(), QRectF(x - side, y - side, side * 2, side * 2), dust.faded(1.6));
    }
    const double fade = 1 - (now - fadeStart) / 0.16;
    if (fade > 0) for (const Node& n : fading) paint(c, n, now, fade); else fading.clear();
    // Nothing twinkles between words, so the frames can stop until the next one.
    for (const Node& n : nodes) paint(c, n, now, 1);
    return until > now || !fading.empty();
}

// MARK: Messages
// Each bubble opens at the full size of its line and the words fill it in, so
// nothing changes width while you read. A new one pushes the stack up.

Messages::Bubble Messages::make(const Scene& s, int n, double scale) const {
    const double u = s.unit(), room = s.w * 0.66 - 52 * u, gap = 9 * u, tall = 34 * u * 1.21;
    Bubble b;
    b.line = n;
    b.right = n % 2;
    double x = 0, y = 0, widest = 0;
    const Range r = s.score->ranges[n];
    for (int k = r.from; k < r.to; ++k) {
        WordSpec spec;
        spec.text = s.score->words[k].text;
        spec.size = 34 * u;
        spec.scale = scale;
        spec.maxWidth = room;
        spec.face = WordSpec::Medium;
        const ArtRef art = WordArt::get(spec);
        if (!art) continue;
        const double wide = std::min(room, art->advance);
        if (x > 0 && x + wide > room) { x = 0; y += tall + 2 * u; }
        b.bits.push_back({art, 26 * u + x + art->origin, 15 * u + y + tall / 2 + 0.5 * u, k, Spring(0), Spring(0)});
        x += wide;
        widest = std::max(widest, x);
        x += gap;
    }
    b.wide = widest + 52 * u;
    b.tall = y + tall + 30 * u;
    return b;
}
void Messages::update(const Scene& s, double now, double scale) {
    const int current = s.current().line;
    const bool rebuild = w != s.w || h != s.h || accent != s.inks[0] || line < 0 || current < line || current > line + 3;
    if (!rebuild && active == s.i) return;
    const bool animate = !rebuild && s.speed > 0 && !s.reduced;
    const double start = now - s.late, speed = std::max(0.1, s.speed);
    w = s.w; h = s.h; unit = s.unit(); accent = s.inks[0];
    if (rebuild) bubbles.clear();
    QVector<int> shown;
    for (int n = current; n >= 0 && shown.size() < 5; --n) if (!s.score->ranges[n].empty()) shown.prepend(n);
    std::erase_if(bubbles, [&](const Bubble& b) { return !shown.contains(b.line) && b.alpha.at(now).value < 0.01; });
    for (int n : shown) {
        if (std::any_of(bubbles.begin(), bubbles.end(), [n](const Bubble& b) { return b.line == n; })) continue;
        Bubble b = make(s, n, scale);
        b.scale = Spring(animate ? 0.5 : 1);
        b.alpha = Spring(animate ? 0 : 1);
        b.y = Spring(1e9);
        for (Bit& bit : b.bits) bit.said = Spring(bit.k <= s.i && !animate ? 1 : 0);
        bubbles.push_back(std::move(b));
    }
    std::sort(bubbles.begin(), bubbles.end(), [](const Bubble& a, const Bubble& b) { return a.line < b.line; });
    double bottom = h * 0.78;
    int age = 0;
    for (auto b = bubbles.rbegin(); b != bubbles.rend(); ++b) {
        const double y = bottom - b->tall, alpha = shown.contains(b->line) && age < 4 ? 1 - age * 0.2 : 0;
        const bool fresh = b->y.to > 1e8;
        if (fresh) b->y = Spring(y);
        if (animate) { b->y.go(y, 15 * speed, start); b->alpha.go(alpha, 16 * speed, start); b->scale.go(1, 15 * speed, start); }
        else { b->y = Spring(y); b->alpha = Spring(alpha); b->scale = Spring(1); }
        for (Bit& bit : b->bits) {
            const double said = bit.k <= s.i, grown = bit.k == s.i && !s.reduced;
            if (animate) { bit.said.go(said, 18 * speed, start); bit.grown.go(grown, 18 * speed, start); } else { bit.said = Spring(said); bit.grown = Spring(grown); }
            until = std::max({until, bit.said.ends(0.004), bit.grown.ends(0.004)});
        }
        until = std::max({until, b->y.ends(0.1), b->alpha.ends(0.004)});
        bottom = y - 12 * unit;
        ++age;
    }
    line = current;
    active = s.i;
    QVector<WordSpec> ahead;
    for (int n = current + 1; n < std::min(current + 3, int(s.score->ranges.size())); ++n) for (int k = s.score->ranges[n].from; k < s.score->ranges[n].to; ++k) {
        WordSpec spec;
        spec.text = s.score->words[k].text; spec.size = 34 * unit; spec.scale = scale; spec.maxWidth = w * 0.66 - 52 * unit; spec.face = WordSpec::Medium;
        ahead.append(spec);
    }
    WordArt::warm(ahead);
}
bool Messages::draw(Canvas& c, double now) {
    const double left = w * 0.12, width = w * 0.76;
    for (const Bubble& b : bubbles) {
        const double alpha = std::clamp(b.alpha.at(now).value, 0.0, 1.0), z = b.scale.at(now).value, y = b.y.at(now).value;
        if (alpha < 0.003) continue;
        const double x = b.right ? left + width - b.wide : left;
        // It opens from the corner that points at whoever is speaking.
        const QPointF corner(b.right ? x + b.wide : x, y + b.tall);
        c.base = QTransform::fromTranslate(-corner.x(), -corner.y()) * QTransform::fromScale(z, z) * QTransform::fromTranslate(corner.x(), corner.y());
        const double large = 32 * unit, small = 8 * unit, radius[4] = {large, large, b.right ? small : large, b.right ? large : small};
        c.round(QRectF(x, y, b.wide, b.tall), radius, Ink(b.right ? QColor(28, 107, 235) : QColor(37, 37, 37), alpha));
        for (const Bit& bit : b.bits) {
            const double said = std::clamp(bit.said.at(now).value, 0.0, 1.0), size = 0.8 + 0.2 * said + 0.06 * bit.grown.at(now).value, half = bit.art->advance / 2, low = bit.art->cap / 2;
            // Each word comes up from below and into focus, then settles.
            const double px = x + bit.x - half * (1 - size), py = y + bit.y + (1 - said) * 13 * unit + low * (1 - size);
            bit.art->draw(c, QTransform(size, 0, 0, size, px, py), Ink(b.right ? QColor(Qt::white) : accent, alpha * said), crisp(said), haze(said));
        }
        c.base = {};
    }
    return until > now;
}
int Messages::hit(QPointF p, double now) const {
    const double left = w * 0.12, width = w * 0.76;
    for (const Bubble& b : bubbles) if (QRectF(b.right ? left + width - b.wide : left, b.y.at(now).value, b.wide, b.tall).contains(p)) return b.line;
    return -1;
}

// MARK: Trails

void Trails::draw(Canvas& c, double w, double h, double phase, double alpha) const {
    const double cx = w / 2, cy = h / 2;
    for (int pass = 0; pass < 3; ++pass) {
        const double t = std::fmod(phase + pass * 0.45, 1.35) / 1.35, z = 0.55 + (1.54 - 0.55) * curve(0.42, 0, 1, 1, t);
        const double glow = steps(t, {{0, 0}, {0.24, 0.14}, {0.72, 0.59}, {1, 0}}) * alpha;
        if (glow < 0.003) continue;
        const Ink ink = Ink::white(glow), soft = ink.faded(0);
        for (int j = 0; j < 27; ++j) {
            const double n = pass * 27 + j, angle = n * 2.39996, r = 0.27 + std::abs(std::sin(n * n * 27.13)) * 0.62;
            const double x = std::cos(angle) * w * 0.66 * z, y = std::sin(angle) * h * 0.66 * z, l = 0.012 + r * r * 0.09;
            const QPointF side = QPointF(-std::sin(angle), std::cos(angle)) * (0.95 * z + 0.4), a(cx + x * r, cy + y * r), b(cx + x * (r + l), cy + y * (r + l));
            const QPointF up[4] = {a, b + side, a, b}, down[4] = {a, b, a, b - side};
            const Ink one[4] = {soft, soft, ink, ink}, two[4] = {ink, ink, soft, soft};
            c.quad(Canvas::white(), up, {0, 0, 1, 1}, one);
            c.quad(Canvas::white(), down, {0, 0, 1, 1}, two);
        }
    }
}

// MARK: Item

LyricStage::LyricStage(QQuickItem* parent) : CanvasItem(parent) {
    wake.setSingleShot(true);
    wake.setTimerType(Qt::PreciseTimer);
    connect(&wake, &QTimer::timeout, this, [this] { update(); });
    if (auto* p = Player::get()) {
        for (auto signal : {&Player::trackChanged, &Player::moved, &Player::lyricsChanged}) connect(p, signal, this, [this] { update(); });
        connect(p->mood, &Mood::changed, this, [this] { update(); });
        connect(p->mood, &Mood::artChanged, this, [this] { update(); });
    }
}
void LyricStage::setMode(const QString& m) {
    if (m == m_mode) return;
    m_mode = m;
    flight.clear(); sky.clear(); chat.clear();
    active = -1;
    emit modeChanged();
    update();
}
bool LyricStage::paint(Canvas& c, double now) {
    Player* p = Player::get();
    if (!p || p->score.words.isEmpty()) return false;
    if (version != p->scoreVersion) { version = p->scoreVersion; flight.clear(); sky.clear(); chat.clear(); active = -1; }
    const double speed = p->track.playing ? std::max(0.1, p->track.rate) : 0;
    const double t = p->track.position() + p->delay() + Player::lead * std::max(0.1, p->track.rate);
    const CueFrame f = p->score.frame(t);
    const bool reduced = p->mood->reduced();
    const double gap = before > 0 ? std::min(0.1, now - before) : 0;
    before = now;
    const bool moving = speed > 0;
    if (m_mode == "Rush" && !reduced) {
        trailPhase += gap * speed;
        const double want = f.index < 0 ? 0 : f.interlude ? 0.36 : 0.82;
        if (streaks.to != want) streaks.go(want, 9, now);
        trails.draw(c, width(), height(), trailPhase, streaks.at(now).value);
    }
    if (f.index < 0) { if (active >= 0) { flight.clear(); sky.clear(); chat.clear(); }
        active = -1;
        if (m_mode == "Rush" && !reduced) return moving;
        if (moving && std::isfinite(f.wake)) {
            const int wait = int(std::clamp((f.wake - t) / speed * 1000 - 12, 0.0, 60000.0));
            if (wait < 25) return true;
            QMetaObject::invokeMethod(this, [this, wait] { wake.start(wait); }, Qt::QueuedConnection);
        }
        return false;
    }
    active = f.index;
    Scene s{&p->score, f.index, width(), height(), p->mood->tones().lettering(), reduced, speed, 0};
    if (moving) s.late = std::clamp((t - p->score.words[f.index].start) / speed, 0.0, 0.020);
    bool busy;
    if (m_mode == "Constellation") { sky.update(s, now, c.ratio); busy = sky.draw(c, now); }
    else if (m_mode == "Messages") { chat.update(s, now, c.ratio); busy = chat.draw(c, now); }
    else { flight.update(s, m_mode, now, c.ratio); busy = flight.draw(c, now); }
    if (m_mode == "Rush" && !reduced) busy = busy || moving;
    // With nothing left to move there is no need for frames until the next word.
    if (!busy && moving && std::isfinite(f.wake)) {
        const int wait = int(std::clamp((f.wake - t) / speed * 1000 - 12, 0.0, 60000.0));
        if (wait < 25) return true;
        QMetaObject::invokeMethod(this, [this, wait] { wake.start(wait); }, Qt::QueuedConnection);
    }
    return busy;
}
void LyricStage::tap(double x, double y) {
    Player* p = Player::get();
    if (!p || overlay || active < 0 || !p->track.seekable()) return;
    if (m_mode == "Messages") {
        const int line = chat.hit({x, y}, FrameClock::now());
        if (line >= 0) p->seekWord(p->lines[line].time);
        return;
    }
    int target = active;
    const Scene s{&p->score, active, width(), height(), {}, false, 0, 0};
    if (m_mode == "Constellation")
        for (int k = s.sky().from; k <= active; ++k) if (std::hypot(s.star(k).x() - x, s.star(k).y() - y) < 42) { p->seekWord(p->score.words[k].start); return; }
    if (m_mode == "Fisheye") {
        if (y < height() * 0.35) target = std::max(0, active - 1);
        if (y > height() * 0.65) target = std::min(active + 1, int(p->score.words.size()) - 1);
    }
    p->seekWord(p->score.words[target].start);
}
