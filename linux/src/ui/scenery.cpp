#include "scenery.h"
#include "../player.h"
#include <cmath>

// MARK: Halo

static double wave(double t) {
    // A smooth loop through the heights a bar takes in two beats.
    static const double at[] = {0, 0.14, 0.47, 0.63, 1}, v[] = {0.27, 1, 0.51, 0.74, 0.27};
    t -= std::floor(t);
    int i = 0;
    while (i < 3 && t >= at[i + 1]) ++i;
    auto slope = [&](int k) { const int a = k == 0 ? 3 : k - 1, b = k == 4 ? 1 : k + 1; const double left = k == 0 ? at[4] - at[3] : at[k] - at[k - 1], right = k == 4 ? at[1] : at[k + 1] - at[k]; return (v[b] - v[a]) / (left + right); };
    const double d = at[i + 1] - at[i], s = (t - at[i]) / d, s2 = s * s, s3 = s2 * s;
    return (2 * s3 - 3 * s2 + 1) * v[i] + (s3 - 2 * s2 + s) * d * slope(i) + (-2 * s3 + 3 * s2) * v[i + 1] + (s3 - s2) * d * slope(i + 1);
}
Halo::Halo(QQuickItem* parent) : CanvasItem(parent) {
    auto* p = Player::get();
    if (!p) return;
    connect(p, &Player::trackChanged, this, [this] { update(); });
    connect(p->mood, &Mood::changed, this, [this] { update(); });
    connect(p->rhythm, &Rhythm::changed, this, [this] { update(); });
    connect(p->rhythm, &Rhythm::pulse, this, [this](double v) { const double now = FrameClock::now(); loud.go(0.24 + v * 1.1, 26, now); heard = now; });
}
bool Halo::paint(Canvas& c, double now) {
    auto* p = Player::get();
    const Mood* mood = p->mood;
    const bool moving = p->track.playing && mood->motion() && !mood->reduced();
    const double strength = mood->intensity(), w = width(), h = height(), thick = mood->thickness() * (small ? 0.5 : 1);
    if (strength <= 0) return false;
    const Tones want = mood->tones();
    if (!ready) { shown = from = goal = want; ready = true; }
    if (want.edges != goal.edges) { from = shown; goal = want; changed = now; }
    const double k = std::clamp((now - changed) / 0.35, 0.0, 1.0);
    for (int e = 0; e < 4; ++e) for (int i = 0; i < 7; ++i) shown.edges[e][i] = blend(from.edges[e][i], goal.edges[e][i], k);
    if ((awake.to > 0) != moving) awake.go(moving, 6, now);
    const double alive = std::clamp(awake.at(now).value, 0.0, 1.0);
    const double gap = before > 0 ? std::min(0.1, now - before) : 0, tempo = std::max(30.0, p->rhythm->bpm());
    before = now;
    phase += gap * alive * tempo / (12 * 60);
    beat += gap * alive * tempo / 120;

    if (radius > 0) { ring(c, strength, thick, alive); return moving || k < 1 || awake.ends(0.01) > now; }

    // A soft strip along each edge: the colors run one way, the light falls off the other.
    static const double fall[6] = {1, 0.95, 0.36, 0.11, 0.035, 0}, place[6] = {0, 0.069, 0.105, 0.34, 0.68, 1};
    const double deep = std::max(12.0, thick * 9);
    for (int e = 0; e < 4; ++e) for (int i = 0; i < 6; ++i) for (int j = 0; j < 5; ++j) {
        const Ink a(shown.edges[e][i], 0.86 * strength), b(shown.edges[e][i + 1], 0.86 * strength);
        const double u0 = i / 6.0, u1 = (i + 1) / 6.0, d0 = place[j] * deep, d1 = place[j + 1] * deep;
        const Ink ink[4] = {a.faded(fall[j]), b.faded(fall[j]), a.faded(fall[j + 1]), b.faded(fall[j + 1])};
        QPointF q[4];
        if (e == Tones::Bottom) { q[0] = {u0 * w, h - d0}; q[1] = {u1 * w, h - d0}; q[2] = {u0 * w, h - d1}; q[3] = {u1 * w, h - d1}; }
        else if (e == Tones::Top) { q[0] = {u0 * w, d0}; q[1] = {u1 * w, d0}; q[2] = {u0 * w, d1}; q[3] = {u1 * w, d1}; }
        else if (e == Tones::Left) { q[0] = {d0, h - u0 * h}; q[1] = {d0, h - u1 * h}; q[2] = {d1, h - u0 * h}; q[3] = {d1, h - u1 * h}; }
        else { q[0] = {w - d0, h - u0 * h}; q[1] = {w - d0, h - u1 * h}; q[2] = {w - d1, h - u0 * h}; q[3] = {w - d1, h - u1 * h}; }
        c.quad(Canvas::white(), q, {0, 0, 1, 1}, ink);
    }
    // Two highlights travel around the window. The head crosses a corner just
    // as the next edge picks up the trail.
    if (alive > 0.01) {
        const double loop = 2 * (w + h), line = std::max(1.0, thick * 0.62), tail = std::min(w, h) * 0.42;
        const int order[4] = {Tones::Bottom, Tones::Right, Tones::Top, Tones::Left};
        double start = 0;
        for (int side = 0; side < 4; ++side) {
            const double length = side % 2 ? h : w;
            const QColor tone = shown.edges[order[side]][3], glint = blend(tone, Qt::white, 0.34);
            for (int run = 0; run < 2; ++run) {
                double head = std::fmod(phase + run * 0.5, 1.0) * loop - start;
                if (head < 0) head += loop;
                if (head > length + tail) continue;
                static const double stop[4] = {0, 0.69, 0.89, 1};
                const Ink ink[4] = {Ink(tone, 0), Ink(tone, strength * alive), Ink(glint, strength * alive), Ink(tone, 0)};
                for (int i = 0; i < 3; ++i) {
                    double a = head - tail + stop[i] * tail, b = head - tail + stop[i + 1] * tail;
                    if (b <= 0 || a >= length) continue;
                    auto mix = [&](double x) { const double t = (x - a) / (b - a); Ink o; o.r = ink[i].r + (ink[i + 1].r - ink[i].r) * t; o.g = ink[i].g + (ink[i + 1].g - ink[i].g) * t; o.b = ink[i].b + (ink[i + 1].b - ink[i].b) * t; o.a = ink[i].a + (ink[i + 1].a - ink[i].a) * t; return o; };
                    const double x = std::max(0.0, a), y = std::min(length, b);
                    const Ink l = mix(x), r = mix(y);
                    QPointF q[4];
                    auto spot = [&](double along, double in) { return side == 0 ? QPointF(along, h - in) : side == 1 ? QPointF(w - in, h - along) : side == 2 ? QPointF(w - along, in) : QPointF(in, along); };
                    q[0] = spot(x, 0); q[1] = spot(y, 0); q[2] = spot(x, line); q[3] = spot(y, line);
                    const Ink all[4] = {l, r, l, r};
                    c.quad(Canvas::white(), q, {0, 0, 1, 1}, all);
                }
            }
            start += length;
        }
    }
    if (!small && mood->showWaves() && mood->waves() > 0) {
        const int n = 39;
        const double step = std::min(11.0, h * 0.52 / n), span = std::min(142.0, w * 0.13) * mood->waves();
        const double live = now - heard < 0.6 ? std::max(0.0, loud.at(now).value) : 1;
        for (int side = 0; side < 2; ++side) for (int i = 0; i < n; ++i) {
            const double pct = double(i) / (n - 1), envelope = std::pow(std::sin(M_PI * pct), 1.35);
            const double full = std::max(1.0, 4 + span * envelope * (0.36 + 0.64 * std::abs(std::sin(23 * pct + 0.7))));
            const double move = 1 + (wave(beat + std::abs(pct - 0.5) * 1.72) - 1) * alive;
            const double wide = std::max(1.0, full * move * live), tall = step * 0.40, y = h / 2 + (n / 2.0 - i - 0.5) * step;
            const double pick = 1.5 + 3 * pct;
            const int low = int(pick);
            const auto& edge = shown.edges[side ? Tones::Right : Tones::Left];
            const Ink ink(blend(edge[low], edge[std::min(6, low + 1)], pick - low), 0.82 * strength);
            // Rounded on the inside, flush with the edge outside.
            const double r = tall / 2, radius[4] = {side ? r : 0.0, side ? 0.0 : r, side ? 0.0 : r, side ? r : 0.0};
            c.round(side ? QRectF(w - wide, y - r, wide + 1, tall) : QRectF(-1, y - r, wide + 1, tall), radius, ink);
        }
    }
    return moving || k < 1 || awake.ends(0.01) > now;
}

// The same light on a window with round corners: it follows the outline.
void Halo::ring(Canvas& c, double strength, double thick, double alive) const {
    const double w = width(), h = height(), deep = std::max(8.0, thick * 6);
    struct Point { QPointF at, in; double way; QColor tone; };
    std::vector<Point> path;
    auto color = [&](QPointF p) {
        const double l = p.x(), r = w - p.x(), t = p.y(), b = h - p.y();
        auto pick = [&](int e, double u) { const double v = std::clamp(u, 0.0, 1.0) * 6; const int i = std::min(5, int(v)); return blend(shown.edges[e][i], shown.edges[e][i + 1], v - i); };
        const double d[4] = {1 / (b + 4), 1 / (t + 4), 1 / (l + 4), 1 / (r + 4)}, all = d[0] + d[1] + d[2] + d[3];
        const QColor q[4] = {pick(0, p.x() / w), pick(1, p.x() / w), pick(2, b / h), pick(3, b / h)};
        double red = 0, green = 0, blue = 0;
        for (int i = 0; i < 4; ++i) { red += q[i].redF() * d[i] / all; green += q[i].greenF() * d[i] / all; blue += q[i].blueF() * d[i] / all; }
        return QColor::fromRgbF(red, green, blue);
    };
    auto line = [&](QPointF a, QPointF b, QPointF in) { const int n = std::max(1, int(std::hypot(b.x() - a.x(), b.y() - a.y()) / 9)); for (int i = 0; i < n; ++i) path.push_back({a + (b - a) * i / n, in, 0, {}}); };
    auto turn = [&](QPointF m, double from) { for (int i = 0; i < 9; ++i) { const double a = from - M_PI / 2 * i / 9; const QPointF d(std::cos(a), std::sin(a)); path.push_back({m + d * radius, -d, 0, {}}); } };
    const double r = radius;
    line({r, h}, {w - r, h}, {0, -1}); turn({w - r, h - r}, M_PI / 2);
    line({w, h - r}, {w, r}, {-1, 0}); turn({w - r, r}, 0);
    line({w - r, 0}, {r, 0}, {0, 1}); turn({r, r}, -M_PI / 2);
    line({0, r}, {0, h - r}, {1, 0}); turn({r, h - r}, M_PI);
    double loop = 0;
    for (size_t i = 0; i < path.size(); ++i) { path[i].tone = color(path[i].at); path[i].way = loop; const QPointF d = path[(i + 1) % path.size()].at - path[i].at; loop += std::hypot(d.x(), d.y()); }
    static const double fall[4] = {0.9, 0.42, 0.10, 0}, place[4] = {0, 0.12, 0.42, 1};
    const double tail = std::min(w, h) * 0.9;
    auto shine = [&](double way) { double most = 0; for (int run = 0; run < 2; ++run) { const double d = std::fmod(std::fmod(phase + run * 0.5, 1.0) * loop - way + 2 * loop, loop); if (d < tail) most = std::max(most, std::min(1.0, d / (tail * 0.08)) * (1 - d / tail)); } return most * alive; };
    for (size_t i = 0; i < path.size(); ++i) {
        const Point &a = path[i], &b = path[(i + 1) % path.size()];
        for (int j = 0; j < 3; ++j) {
            const QPointF q[4] = {a.at + a.in * place[j] * deep, b.at + b.in * place[j] * deep, a.at + a.in * place[j + 1] * deep, b.at + b.in * place[j + 1] * deep};
            const Ink x(a.tone, 0.8 * strength), y(b.tone, 0.8 * strength), all[4] = {x.faded(fall[j]), y.faded(fall[j]), x.faded(fall[j + 1]), y.faded(fall[j + 1])};
            c.quad(Canvas::white(), q, {0, 0, 1, 1}, all);
        }
        const double s = shine(a.way), t = shine(b.way), thin = std::max(1.2, thick * 0.7);
        if (s < 0.01 && t < 0.01) continue;
        const QPointF q[4] = {a.at, b.at, a.at + a.in * thin, b.at + b.in * thin};
        const Ink x(blend(a.tone, Qt::white, 0.34), s * strength), y(blend(b.tone, Qt::white, 0.34), t * strength), all[4] = {x, y, x, y};
        c.quad(Canvas::white(), q, {0, 0, 1, 1}, all);
    }
}

// MARK: Art

static void watch(CanvasItem* item) {
    if (auto* p = Player::get()) QObject::connect(p->mood, &Mood::artChanged, item, [item] { item->update(); });
}
static QRectF fill(const Pic& pic, double w, double h) {
    // Which part of the picture covers this space.
    const double a = pic.width() / pic.height(), b = w / h;
    return a > b ? QRectF((1 - b / a) / 2, 0, b / a, 1) : QRectF(0, (1 - a / b) / 2, 1, a / b);
}
ArtField::ArtField(QQuickItem* parent) : CanvasItem(parent) { watch(this); }
void ArtField::field(Canvas& c, const PicRef& art, const PicRef& blur, double alpha, bool expanded) const {
    const double W = width(), H = height();
    if (alpha <= 0) return;
    if (radius > 0) { c.round({0, 0, W, H}, radius, Ink::white(alpha), blur, fill(*blur, W, H)); return; }
    c.image(blur, {0, 0, W, H}, Ink::white(alpha), fill(*blur, W, H));
    if (!expanded) return;
    const double ratio = art->width() / std::max(1.0, art->height()), available = art->height() / c.ratio;
    const double h = std::min(available, std::max(H * 1.06, std::min(H * 1.28, W / ratio))), w = h * ratio;
    if (available < H * 0.75) c.rect({0, 0, W, H}, Ink::black(0.45 * alpha));
    if (h < H * 0.65) return;
    // The sides mirror the cover and dissolve into its colors.
    auto across = [&](double x) { const double u = x / W; return u < 0.16 ? u / 0.16 : u > 0.84 ? (1 - u) / 0.16 : 1.0; };
    const double tall = std::min(h, H), y0 = (H - tall) / 2;
    const bool soft = h < H;
    for (int side = -1; side <= 1; ++side) {
        const double left = W / 2 - w / 2 + side * (w - 0.4), right = left + w;
        std::vector<double> xs{std::max(0.0, left), std::min(W, right)};
        if (xs[0] >= xs[1]) continue;
        for (double x : {W * 0.16, W * 0.84}) if (x > xs.front() && x < xs.back()) xs.push_back(x);
        std::sort(xs.begin(), xs.end());
        for (size_t i = 0; i + 1 < xs.size(); ++i) for (int row = 0; row < (soft ? 3 : 1); ++row) {
            const double a = xs[i], b = xs[i + 1];
            const double t0 = soft ? std::array{0.0, 0.2, 0.8}[size_t(row)] : 0, t1 = soft ? std::array{0.2, 0.8, 1.0}[size_t(row)] : 1;
            const double f0 = soft && row == 0 ? 0 : 1, f1 = soft && row == 2 ? 0 : 1;
            auto u = [&](double x) { const double v = (x - left) / w; return side ? 1 - v : v; };
            const double ya = y0 + tall * t0, yb = y0 + tall * t1, va = (ya - (H - h) / 2) / h, vb = (yb - (H - h) / 2) / h;
            const QPointF q[4] = {{a, ya}, {b, ya}, {a, yb}, {b, yb}};
            const Ink ink[4] = {Ink::white(across(a) * f0 * alpha), Ink::white(across(b) * f0 * alpha), Ink::white(across(a) * f1 * alpha), Ink::white(across(b) * f1 * alpha)};
            c.quad(art, q, QRectF(QPointF(u(a), va), QPointF(u(b), vb)), ink);
        }
    }
}
bool ArtField::paint(Canvas& c, double now) {
    Mood* mood = Player::get()->mood;
    const PicRef a = mood->art(), b = mood->blur();
    if (a != art || b != blur) {
        if (art) { oldArt = art; oldBlur = blur; changed = now; }
        art = a; blur = b;
    }
    const double t = std::clamp((now - changed) / 0.35, 0.0, 1.0), k = t * t * (3 - 2 * t);
    if (k < 1) field(c, oldArt, oldBlur, 1, look == "field");
    field(c, art, blur, k < 1 ? k : 1, look == "field");
    if (k >= 1) { oldArt.reset(); oldBlur.reset(); }
    return k < 1;
}

Sleeve::Sleeve(QQuickItem* parent) : CanvasItem(parent) { watch(this); }
bool Sleeve::paint(Canvas& c, double now) {
    Mood* mood = Player::get()->mood;
    const PicRef a = plain ? mood->plainCover() : mood->art();
    if (a != art) { if (art) { old = art; changed = now; } art = a; }
    const double t = std::clamp((now - changed) / 0.35, 0.0, 1.0);
    auto show = [&](const PicRef& pic, double alpha) {
        QRectF space(0, 0, width(), height()), uv(0, 0, 1, 1);
        if (square) uv = fill(*pic, width(), height());
        else {
            // Never larger than the picture itself.
            const double k = std::min({1 / c.ratio, width() / pic->width(), height() / pic->height()});
            const QSizeF size(pic->width() * k, pic->height() * k);
            space = QRectF(QPointF((width() - size.width()) / 2, (height() - size.height()) / 2), size);
        }
        const double r = radius >= 0 ? radius : std::min(12.0, std::min(space.width(), space.height()) * 0.04);
        if (!square) {
            // The shadow is one soft light, stretched under the cover.
            const double blur = std::min(32.0, space.width() * 0.075) * 2.2, down = std::min(18.0, space.width() * 0.045);
            const QRectF s = space.translated(0, down).adjusted(-blur, -blur, blur, blur);
            const double bx = std::min(blur * 2, s.width() / 2), by = std::min(blur * 2, s.height() / 2);
            const double xs[4] = {s.left(), s.left() + bx, s.right() - bx, s.right()}, ys[4] = {s.top(), s.top() + by, s.bottom() - by, s.bottom()}, us[4] = {0, 0.5, 0.5, 1};
            for (int i = 0; i < 3; ++i) for (int j = 0; j < 3; ++j)
                if (xs[i + 1] > xs[i] && ys[j + 1] > ys[j]) c.image(Canvas::glow(), QRectF(QPointF(xs[i], ys[j]), QPointF(xs[i + 1], ys[j + 1])), Ink::black(0.42 * alpha), QRectF(QPointF(us[i], us[j]), QPointF(us[i + 1], us[j + 1])));
        }
        c.round(space, r, Ink::white(alpha), pic, uv);
        if (!square) c.outline(space, r, 0.8, Ink::white(0.13 * alpha));
    };
    if (t < 1 && old) show(old, 1);
    show(art, t < 1 && old ? t : 1);
    if (t >= 1) old.reset();
    return t < 1;
}
