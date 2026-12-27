#include "flow.h"
#include "../core/text.h"
#include "../player.h"
#include <QCursor>
#include <cmath>

FlowView::FlowView(QQuickItem* parent) : CanvasItem(parent) {
    setAcceptHoverEvents(true);
    setAcceptedMouseButtons(Qt::LeftButton);
    resume.setSingleShot(true);
    resume.setInterval(4000);
    connect(&resume, &QTimer::timeout, this, &FlowView::follow);
    wake.setSingleShot(true);
    wake.setTimerType(Qt::PreciseTimer);
    connect(&wake, &QTimer::timeout, this, [this] { update(); });
    if (auto* p = Player::get()) for (auto signal : {&Player::trackChanged, &Player::moved, &Player::lyricsChanged}) connect(p, signal, this, [this] { update(); });
}
void FlowView::geometryChange(const QRectF& now, const QRectF& before) {
    if (now.width() != before.width()) laid = false;
    CanvasItem::geometryChange(now, before);
}
void FlowView::layout() {
    Player* p = Player::get();
    em = 32 * m_unit;
    const double space = WordArt::advanceOf("a a", WordSpec::SemiBold, em) - 2 * WordArt::advanceOf("a", WordSpec::SemiBold, em), leading = em * 1.21 + 4 * m_unit;
    rows.clear();
    double y = 0;
    for (const Line& line : p->lines) {
        Row row;
        row.y = y;
        const double count = std::max(1, Text::count(line.text));
        double x = 0, top = 12 * m_unit;
        for (const auto& token : Text::tokens(line.text)) {
            double wide = WordArt::advanceOf(token.text, WordSpec::SemiBold, em);
            // Text without spaces, such as Japanese, still has to wrap.
            if (wide > width()) {
                const auto cut = Text::breaks(token.text);
                int from = 0;
                while (from + 1 < cut.size()) {
                    int to = from + 1;
                    while (to + 1 < cut.size() && x + WordArt::advanceOf(token.text.mid(cut[from], cut[to + 1] - cut[from]), WordSpec::SemiBold, em) <= width()) ++to;
                    const QString part = token.text.mid(cut[from], cut[to] - cut[from]);
                    wide = WordArt::advanceOf(part, WordSpec::SemiBold, em);
                    if (x > 0 && x + wide > width()) { x = 0; top += leading; continue; }
                    row.bits.append({part, x, top, wide, (token.start + from) / count, (token.start + to) / count});
                    from = to;
                    x += wide;
                }
                x += space;
                continue;
            }
            if (x > 0 && x + wide > width()) { x = 0; top += leading; }
            row.bits.append({token.text, x, top, wide, token.start / count, (token.start + Text::count(token.text)) / count});
            x += wide + space;
        }
        row.tall = top + em * 1.21 + 12 * m_unit;
        y += row.tall;
        rows.append(row);
    }
    total = y;
    laid = true;
    fresh = true;
}
bool FlowView::paint(Canvas& c, double now) {
    Player* p = Player::get();
    if (!p || p->lines.isEmpty()) return false;
    if (version != p->scoreVersion || !laid || density != c.ratio || rows.size() != p->lines.size()) { version = p->scoreVersion; density = c.ratio; layout(); if (active >= p->lines.size()) active = -1; }
    const double speed = p->track.playing ? std::max(0.1, p->track.rate) : 0, t = p->track.position() + p->delay();
    const bool reduced = p->mood->reduced();
    int current = -1;
    double next = INFINITY;
    for (int i = 0; i < p->lines.size(); ++i) {
        if (Score::isBreak(p->lines[i].text)) continue;
        if (p->lines[i].time <= t) current = i; else { next = std::min(next, p->lines[i].time); break; }
    }
    // The line grows on the same curve that scrolls it into place.
    const double pace = 13;
    const bool snap = fresh || reduced;
    if (!m_scrolling && !rows.isEmpty()) {
        const double goal = rows[std::max(0, current)].y;
        if (snap) scroll = Spring(goal); else if (scroll.to != goal) scroll.go(goal, pace, now);
    }
    active = current;
    fresh = false;
    double end = scroll.ends(0.1);
    const double top = height() * 0.30 - scroll.at(now).value;
    auto fade = [this](double y) {
        const double q = y / height();
        return q < 0.06 ? std::max(0.0, q / 0.06) : q > 0.78 ? std::max(0.0, 1 - (q - 0.78) / 0.22) : 1.0;
    };
    QVector<WordSpec> ahead;
    for (int i = 0; i < rows.size(); ++i) {
        Row& row = rows[i];
        const bool on = i == active, lit = on || i == hover;
        const double big = lit || m_scrolling || reduced ? 1 : 0, light = lit ? 1 : m_scrolling ? 0.66 : std::abs(i - active) == 1 ? 0.58 : 0.40;
        if (snap) { row.size = Spring(big); row.light = Spring(light); }
        else { if (row.size.to != big) row.size.go(big, pace, now); if (row.light.to != light) row.light.go(light, i == hover ? 24 : pace, now); }
        end = std::max({end, row.size.ends(0.002), row.light.ends(0.004)});
        const double y = top + row.y;
        if (y + row.tall < -em || y > height() + em) {
            if (y > height() && y < height() + em * 6) for (const Bit& b : row.bits) { WordSpec s; s.text = b.text; s.size = em; s.scale = c.ratio; s.face = WordSpec::SemiBold; ahead.append(s); }
            continue;
        }
        const Line& line = p->lines[i];
        const double close = i + 1 < p->lines.size() ? p->lines[i + 1].time : p->track.duration > 0 ? p->track.duration : line.time + 4;
        const double z = 0.94 + 0.06 * row.size.at(now).value, alpha = row.light.at(now).value;
        const double middle = y + row.tall / 2;
        for (const Bit& b : row.bits) {
            WordSpec spec;
            spec.text = b.text; spec.size = em; spec.scale = c.ratio; spec.face = WordSpec::SemiBold;
            const ArtRef art = WordArt::get(spec);
            if (!art) continue;
            double filled = 1, lift = 0;
            if (on && !reduced) {
                const double a = line.moment(b.a, close), e = std::max(a + 0.06, line.moment(b.b, close));
                filled = std::clamp((t - a) / (e - a), 0.0, 1.0);
                // Each word lifts onto its line as it is sung.
                const double rise = std::clamp((t - a + 0.06) / std::min(0.6, std::max(0.34, e - a)), 0.0, 1.0);
                lift = em * 0.05 * (1 - (1 - std::pow(1 - rise, 3.2)));
            }
            const double cx = (b.x + art->origin) * z, cy = middle + (y + b.y + em * 0.605 + lift - middle) * z;
            const double hw = art->size.width() / 2 * z, hh = art->size.height() / 2 * z;
            // The light has a soft edge about half a letter wide.
            const double soft = em * 0.55 * z, from = cx - hw, to = cx + hw, inkL = b.x * z, inkR = (b.x + b.wide) * z;
            const double edge = inkL - soft / 2 + (inkR - inkL + soft) * filled;
            double cuts[4] = {from, std::clamp(edge - soft / 2, from, to), std::clamp(edge + soft / 2, from, to), to};
            const double low = 0.42;
            auto shade = [&](double x) { return !on || reduced || filled >= 1 ? 1.0 : filled <= 0 && x > inkL ? low : 1 - (1 - low) * std::clamp((x - (edge - soft / 2)) / soft, 0.0, 1.0); };
            const double aTop = fade(cy - hh) * alpha, aBottom = fade(cy + hh) * alpha;
            for (int k = 0; k < 3; ++k) {
                if (cuts[k + 1] - cuts[k] < 0.01) continue;
                const QPointF q[4] = {{cuts[k], cy - hh}, {cuts[k + 1], cy - hh}, {cuts[k], cy + hh}, {cuts[k + 1], cy + hh}};
                const double l = shade(cuts[k]), r = shade(cuts[k + 1]);
                const Ink all[4] = {Ink::white(l * aTop), Ink::white(r * aTop), Ink::white(l * aBottom), Ink::white(r * aBottom)};
                c.quad(art->image, q, {(cuts[k] - from) / (to - from), 0, (cuts[k + 1] - cuts[k]) / (to - from), 1}, all);
            }
        }
    }
    WordArt::warm(ahead);
    if (end > now) return true;
    if (!speed) return false;
    if (active >= 0 && !reduced) {
        const double close = active + 1 < p->lines.size() ? p->lines[active + 1].time : t + 4;
        if (t < p->lines[active].sweepEnd(close) + 0.6) return true;
    }
    if (std::isfinite(next)) {
        const int wait = int(std::clamp((next - t) / speed * 1000 - 12, 0.0, 60000.0));
        if (wait < 25) return true;
        QMetaObject::invokeMethod(this, [this, wait] { wake.start(wait); }, Qt::QueuedConnection);
    }
    return false;
}
int FlowView::at(double y) const {
    const double place = y - height() * 0.30 + scroll.at(FrameClock::now()).value;
    for (int i = 0; i < rows.size(); ++i) if (place >= rows[i].y && place < rows[i].y + rows[i].tall) return i;
    return -1;
}
void FlowView::touch() {
    if (!m_scrolling) { m_scrolling = true; emit scrollingChanged(); }
    resume.start();
}
void FlowView::scrollBy(double d) {
    const double now = FrameClock::now(), goal = std::clamp(scroll.to + d, 0.0, std::max(0.0, total - em * 2));
    touch();
    scroll.go(goal, 22, now);
    update();
}
void FlowView::follow() {
    resume.stop();
    if (!m_scrolling) return;
    m_scrolling = false;
    emit scrollingChanged();
    update();
}
void FlowView::wheelEvent(QWheelEvent* e) {
    const double d = e->pixelDelta().isNull() ? e->angleDelta().y() / 120.0 * em * 2.4 : e->pixelDelta().y();
    scrollBy(-d);
    e->accept();
}
void FlowView::hoverMoveEvent(QHoverEvent* e) {
    const bool can = Player::get()->track.seekable();
    const int i = can ? at(e->position().y()) : -1;
    if (i == hover) return;
    hover = i;
    setCursor(hover >= 0 ? Qt::PointingHandCursor : Qt::ArrowCursor);
    update();
}
void FlowView::hoverLeaveEvent(QHoverEvent*) { hover = -1; update(); }
void FlowView::mousePressEvent(QMouseEvent* e) { dragging = true; dragged = false; dragY = e->position().y(); e->accept(); }
void FlowView::mouseMoveEvent(QMouseEvent* e) {
    const double d = dragY - e->position().y();
    if (!dragged && std::abs(d) < 8) return;
    dragged = true;
    dragY = e->position().y();
    scrollBy(d);
}
void FlowView::mouseReleaseEvent(QMouseEvent* e) {
    dragging = false;
    if (dragged) return;
    Player* p = Player::get();
    const int i = at(e->position().y());
    if (i < 0 || !p->track.seekable()) return;
    p->seekWord(p->lines[i].time);
    m_scrolling = false;
    resume.stop();
    emit scrollingChanged();
    update();
}
