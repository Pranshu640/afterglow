#include "wordart.h"
#include <QCache>
#include <QDirIterator>
#include <QFontDatabase>
#include <QFontMetricsF>
#include <QGlyphRun>
#include <QMutex>
#include <QPainter>
#include <QPainterPath>
#include <QRawFont>
#include <QSet>
#include <QTextLayout>
#include <QThreadPool>
#include <cmath>

void loadFonts() {
    for (QDirIterator it(":/assets/fonts", {"*.otf"}); it.hasNext();) QFontDatabase::addApplicationFont(it.next());
}
QFont WordArt::font(WordSpec::Face face, double size) {
    QFont f(face == WordSpec::Serif ? "Source Serif 4 Display" : "Inter Display");
    f.setPixelSize(100);            // set exactly by scaling, so sizes never round
    f.setWeight(face == WordSpec::Serif ? QFont::Black : face == WordSpec::Medium ? QFont::Medium : face == WordSpec::SemiBold ? QFont::DemiBold : QFont::ExtraBold);
    f.setItalic(face == WordSpec::Serif || face == WordSpec::HeavyItalic);
    f.setHintingPreference(QFont::PreferNoHinting);
    f.setKerning(true);
    if (face != WordSpec::Medium) f.setLetterSpacing(QFont::AbsoluteSpacing, face == WordSpec::SemiBold ? -0.6 : -2.2);
    if (size > 0) f.setPixelSize(std::max(1, int(std::round(size))));
    return f;
}
QString WordSpec::key() const {
    return text + QChar(1) + QString::number(size, 'f', 2) + QChar(1) + QString::number(scale, 'f', 2) + QChar(1) + QString::number(std::min(maxWidth, 1e5), 'f', 1) + QChar(1)
        + QString::number(face) + (bulge ? 'b' : '-') + (smear ? 's' : '-') + (bulge ? QString::number(lo, 'f', 3) + ',' + QString::number(hi, 'f', 3) : QString());
}

namespace {
// A line of text as outlines at 100 units per em, on a baseline at zero.
struct Shape { QPainterPath path; QList<QPair<QPointF, QGlyphRun>> pictures; double advance = 0, cap = 72; };
Shape outline(const QString& text, WordSpec::Face face) {
    const QFont f = WordArt::font(face, 0);
    Shape s;
    QTextLayout layout(text, f);
    QTextOption option;
    option.setWrapMode(QTextOption::NoWrap);
    option.setUseDesignMetrics(true);
    layout.setTextOption(option);
    layout.beginLayout();
    QTextLine line = layout.createLine();
    if (line.isValid()) line.setLineWidth(1e7);
    layout.endLayout();
    if (!line.isValid()) return s;
    s.advance = line.naturalTextWidth();
    s.cap = QFontMetricsF(f).capHeight();
    for (const QGlyphRun& run : layout.glyphRuns()) {
        const QRawFont raw = run.rawFont();
        const auto ids = run.glyphIndexes();
        const auto points = run.positions();
        bool pictures = false;
        for (int i = 0; i < ids.size() && !pictures; ++i) pictures = raw.pathForGlyph(ids[i]).isEmpty() && !raw.boundingRect(ids[i]).isEmpty();
        if (pictures) { s.pictures.append({QPointF(0, -line.ascent()), run}); continue; }
        for (int i = 0; i < ids.size(); ++i) s.path.addPath(raw.pathForGlyph(ids[i]).translated(points[i].x(), points[i].y() - line.ascent()));
    }
    s.path.setFillRule(Qt::WindingFill);
    return s;
}
// Three box blurs look like a Gaussian and cost the same for any size.
void smooth(std::vector<float>& a, int w, int h, double sigma) {
    if (sigma < 0.3) return;
    const double ideal = std::sqrt(12 * sigma * sigma / 3 + 1);
    int low = int(ideal);
    if (low % 2 == 0) --low;
    const int m = int(std::round((12 * sigma * sigma - 3 * low * low - 12 * low - 9) / (-4.0 * low - 4)));
    std::vector<float> b(a.size());
    for (int pass = 0; pass < 3; ++pass) {
        const int r = ((pass < m ? low : low + 2) - 1) / 2;
        const float k = 1.f / (2 * r + 1);
        for (int y = 0; y < h; ++y) {
            const float* in = &a[size_t(y) * w]; float* out = &b[size_t(y) * w];
            float sum = 0;
            for (int x = -r; x <= r; ++x) sum += in[std::clamp(x, 0, w - 1)];
            for (int x = 0; x < w; ++x) { out[x] = sum * k; sum += in[std::min(w - 1, x + r + 1)] - in[std::max(0, x - r)]; }
        }
        std::vector<float> sums(w, 0.f);
        for (int y = -r; y <= r; ++y) { const float* in = &b[size_t(std::clamp(y, 0, h - 1)) * w]; for (int x = 0; x < w; ++x) sums[x] += in[x]; }
        for (int y = 0; y < h; ++y) {
            float* out = &a[size_t(y) * w];
            const float *add = &b[size_t(std::min(h - 1, y + r + 1)) * w], *cut = &b[size_t(std::max(0, y - r)) * w];
            for (int x = 0; x < w; ++x) { out[x] = sums[x] * k; sums[x] += add[x] - cut[x]; }
        }
    }
}
// An image grown by an edge, at another scale.
QImage placed(const QImage& source, double scale, double edge, QSize size) {
    QImage out(size, QImage::Format_ARGB32_Premultiplied);
    out.fill(Qt::transparent);
    QPainter p(&out);
    p.setRenderHint(QPainter::SmoothPixmapTransform);
    const QSizeF want(source.width() * scale, source.height() * scale);
    p.drawImage(QRectF(QPointF(edge, edge), want), source.scaled(std::max(1, int(std::ceil(want.width()))), std::max(1, int(std::ceil(want.height()))), Qt::IgnoreAspectRatio, Qt::SmoothTransformation));
    return out;
}
}

QImage blurred(const QImage& source, double sigma) {
    const QImage in = source.convertToFormat(QImage::Format_ARGB32_Premultiplied);
    const int w = in.width(), h = in.height();
    std::vector<float> plane[4];
    for (int c = 0; c < 4; ++c) {
        plane[c].resize(size_t(w) * h);
        for (int y = 0; y < h; ++y) { const auto* row = reinterpret_cast<const uchar*>(in.constScanLine(y)); for (int x = 0; x < w; ++x) plane[c][size_t(y) * w + x] = row[x * 4 + c]; }
        smooth(plane[c], w, h, sigma);
    }
    QImage out(w, h, QImage::Format_ARGB32_Premultiplied);
    for (int y = 0; y < h; ++y) {
        auto* row = out.scanLine(y);
        for (int x = 0; x < w; ++x) for (int c = 0; c < 4; ++c) row[x * 4 + c] = uchar(std::clamp(plane[c][size_t(y) * w + x] + 0.5f, 0.f, 255.f));
    }
    return out;
}

ArtRef WordArt::make(const WordSpec& spec) {
    Shape shape = outline(spec.text, spec.face);
    QRectF box = shape.path.boundingRect();
    for (const auto& [at, run] : shape.pictures) box = box.united(run.boundingRect().translated(at));
    if (box.isEmpty() || !std::isfinite(box.width())) return {};
    auto art = std::make_shared<WordArt>();
    double em = spec.size;
    if (box.width() * em / 100 > spec.maxWidth) em = spec.maxWidth / box.width() * 100;
    const double k = em / 100, middle = -shape.cap / 2;        // y runs down
    if (spec.bulge && spec.text.size() > 1 && shape.pictures.isEmpty()) {
        // Swell the middle letters and turn the outside ones away.
        const double lo = spec.lo, hi = spec.hi;
        auto swell = [&](QPointF p) {
            const double x = lo + (p.x() - box.left()) / box.width() * (hi - lo), y = p.y() - middle;
            return QPointF(box.center().x() + (bend(x) - bend((lo + hi) / 2)) * box.width() / (hi - lo), middle + y * (1.10 - 0.22 * x * x));
        };
        for (int i = 0; i < shape.path.elementCount(); ++i) { const QPointF p = swell(shape.path.elementAt(i)); shape.path.setElementPositionAt(i, p.x(), p.y()); }
        box = shape.path.boundingRect();
    }
    const double pad = 4, half = std::ceil(std::max({em * 0.60, (box.bottom() - middle) * k, (middle - box.top()) * k})) + pad;
    const double w = std::ceil(box.width() * k) + pad * 2, h = half * 2, s = spec.scale;
    QImage image(int(std::ceil(w * s)), int(std::ceil(h * s)), QImage::Format_ARGB32_Premultiplied);
    image.fill(Qt::transparent);
    {
        QPainter p(&image);
        p.setRenderHints(QPainter::Antialiasing | QPainter::SmoothPixmapTransform | QPainter::TextAntialiasing);
        p.scale(s, s);
        p.translate(w / 2 - box.center().x() * k, half - middle * k);
        p.scale(k, k);
        p.setPen(Qt::white);
        p.fillPath(shape.path, Qt::white);
        for (const auto& [at, run] : shape.pictures) { p.drawGlyphRun(at, run); art->colored = true; }
    }
    art->size = {image.width() / s, image.height() / s};
    art->ink = box.width() * k;
    art->cap = shape.cap * k;
    art->em = em;
    art->advance = shape.advance * k;
    art->origin = box.center().x() * k;
    // The same word out of focus, for arrivals.
    const double r = std::max(0.1, std::min(1.0, s * 0.35)), edge = std::ceil(em * 0.34);
    const QSize small(int(std::ceil((art->size.width() + edge * 2) * r)), int(std::ceil((art->size.height() + edge * 2) * r)));
    const QImage soft = blurred(placed(image, r / s, edge * r, small), em * 0.085 * r);
    art->softSize = {small.width() / r, small.height() / r};
    art->soft = std::make_shared<const Pic>(soft, false);
    if (spec.smear) {
        // The same word stretched away from the vanishing point, for the exit.
        // Half resolution is plenty for something this soft.
        const double q = std::min(1.0, s * 0.5), room = em * 0.9;
        const QSize full(int(std::ceil((art->size.width() + room * 2) * q)), int(std::ceil((art->size.height() + room * 2) * q)));
        const QImage source = placed(image, q / s, room * q, full);
        const int steps = 14;
        std::vector<float> sum(size_t(full.width()) * full.height() * 4, 0.f);
        const QPointF center(full.width() / 2.0, full.height() / 2.0 - em * 0.3 * q);
        for (int i = 0; i < steps; ++i) {
            QImage layer(full, QImage::Format_ARGB32_Premultiplied);
            layer.fill(Qt::transparent);
            QPainter p(&layer);
            p.setRenderHint(QPainter::SmoothPixmapTransform);
            const double z = 1 + 0.16 * i / (steps - 1);
            p.translate(center); p.scale(z, z); p.translate(-center);
            p.drawImage(0, 0, source);
            p.end();
            for (int y = 0; y < full.height(); ++y) { const uchar* row = layer.constScanLine(y); float* to = &sum[size_t(y) * full.width() * 4]; for (int x = 0; x < full.width() * 4; ++x) to[x] += row[x]; }
        }
        QImage smear(full, QImage::Format_ARGB32_Premultiplied);
        for (int y = 0; y < full.height(); ++y) { uchar* row = smear.scanLine(y); const float* from = &sum[size_t(y) * full.width() * 4]; for (int x = 0; x < full.width() * 4; ++x) row[x] = uchar(from[x] / steps + 0.5f); }
        art->smearSize = {full.width() / q, full.height() / q};
        art->smear = std::make_shared<const Pic>(smear, false);
        art->bytes += smear.sizeInBytes();
    }
    art->bytes += image.sizeInBytes() + soft.sizeInBytes();
    art->image = std::make_shared<const Pic>(image, true);
    return art;
}

static QMutex door;
static QCache<QString, ArtRef>& shelf() { static QCache<QString, ArtRef> c(96 * 1024); return c; }   // in kilobytes
ArtRef WordArt::get(const WordSpec& spec) {
    const QString key = spec.key();
    { QMutexLocker l(&door); if (auto* found = shelf().object(key)) return *found; }
    ArtRef art = make(spec);
    if (art) { QMutexLocker l(&door); shelf().insert(key, new ArtRef(art), int(art->bytes / 1024) + 1); }
    return art;
}
void WordArt::warm(const QVector<WordSpec>& specs) {
    static QSet<QString> busy;
    for (const WordSpec& spec : specs) {
        const QString key = spec.key();
        { QMutexLocker l(&door); if (busy.contains(key) || shelf().contains(key)) continue; busy.insert(key); }
        QThreadPool::globalInstance()->start([spec, key] { get(spec); QMutexLocker l(&door); busy.remove(key); });
    }
}
double WordArt::advanceOf(const QString& text, WordSpec::Face face, double size) {
    static QHash<QString, double> known;
    static QMutex guard;
    const QString key = text + QChar(1) + QString::number(face);
    { QMutexLocker l(&guard); auto it = known.constFind(key); if (it != known.constEnd()) return *it * size; }
    QTextLayout layout(text, font(face, 0));
    layout.beginLayout();
    QTextLine line = layout.createLine();
    if (line.isValid()) line.setLineWidth(1e7);
    layout.endLayout();
    const double w = line.isValid() ? line.naturalTextWidth() / 100 : 0;
    QMutexLocker l(&guard);
    if (known.size() > 6000) known.clear();
    known.insert(key, w);
    return w * size;
}
double WordArt::width(const QString& text) { return advanceOf(text, WordSpec::Heavy, 1); }

static void place(Canvas& c, const PicRef& pic, const QSizeF& size, const QTransform& t, const Ink& ink) {
    if (ink.a <= 0.002f) return;
    const double w = size.width() / 2, h = size.height() / 2;
    const QPointF p[4] = {t.map(QPointF(-w, -h)), t.map(QPointF(w, -h)), t.map(QPointF(-w, h)), t.map(QPointF(w, h))};
    const Ink all[4] = {ink, ink, ink, ink};
    c.quad(pic, p, {0, 0, 1, 1}, all);
}
void WordArt::draw(Canvas& c, const QTransform& t, const Ink& ink, double sharp, double haze) const {
    const Ink tint = colored ? Ink::white(ink.a) : ink;
    if (haze > 0.002) place(c, soft, softSize, t, tint.faded(haze));
    if (sharp > 0.002) place(c, image, size, t, tint.faded(sharp));
}
