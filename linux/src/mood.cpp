#include "mood.h"
#include "ui/wordart.h"
#include <QFontDatabase>
#include <QPainter>
#include <QPainterPath>
#include <QThreadPool>
#include <cmath>

QColor blend(const QColor& a, const QColor& b, double t) {
    return QColor::fromRgbF(a.redF() + (b.redF() - a.redF()) * t, a.greenF() + (b.greenF() - a.greenF()) * t, a.blueF() + (b.blueF() - a.blueF()) * t);
}
Tones::Tones() { for (auto& e : edges) e.fill(Qt::gray); }
Tones::Tones(const QColor& a, const QColor& b) {
    for (int i = 0; i < 7; ++i) { edges[Bottom][i] = edges[Top][i] = blend(a, b, i / 6.0); edges[Left][i] = a; edges[Right][i] = b; }
}
QVector<uchar> coverGrid(const QImage& image) {
    const QImage g = image.convertToFormat(QImage::Format_RGB32).scaled(12, 12, Qt::IgnoreAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_RGBA8888);
    QVector<uchar> out;
    for (int y = 0; y < 12; ++y) for (int x = 0; x < 48; ++x) out.append(g.constScanLine(y)[x]);
    return out;
}
Tones Tones::sample(const QImage& art) {
    if (art.isNull()) return {};
    const auto pixels = coverGrid(art);
    const int n = 12;
    // Average a neighborhood at each anchor. A soft color-distance weight
    // avoids gray seams between two different regions of pigment.
    using RGB = std::array<double, 3>;
    auto swatch = [&](double u, double v) {
        const double x = 1.25 + 8.5 * u, y = 1.25 + 8.5 * v;
        QVector<QPair<RGB, double>> samples;
        RGB mean{0, 0, 0};
        double total = 0;
        for (int j = 0; j < n; ++j) for (int i = 0; i < n; ++i) {
            const double d2 = (i - x) * (i - x) + (j - y) * (j - y);
            if (d2 > 24) continue;
            const int k = (j * n + i) * 4;
            const RGB c{pixels[k] / 255.0, pixels[k + 1] / 255.0, pixels[k + 2] / 255.0};
            const double weight = std::exp(-d2 / 5.5) * (0.18 + 0.82 * std::max({c[0], c[1], c[2]}));
            for (int q = 0; q < 3; ++q) mean[q] += c[q] * weight;
            total += weight;
            samples.append({c, weight});
        }
        for (double& m : mean) m /= total;
        RGB rgb{0, 0, 0};
        double sum = 0;
        for (const auto& [c, w] : samples) {
            double d = 0;
            for (int q = 0; q < 3; ++q) d += (c[q] - mean[q]) * (c[q] - mean[q]);
            const double weight = w / (0.1 + d);
            for (int q = 0; q < 3; ++q) rgb[q] += c[q] * weight;
            sum += weight;
        }
        for (double& c : rgb) c /= sum;
        // Raise dark artwork proportionally, preserving channel ratios.
        const double high = std::max({rgb[0], rgb[1], rgb[2]});
        if (high < 0.035) rgb = {0.15, 0.15, 0.15};
        else for (double& c : rgb) c *= std::min(3.4, std::pow(high, -0.51));
        return QColor::fromRgbF(std::min(1.0, rgb[0]), std::min(1.0, rgb[1]), std::min(1.0, rgb[2]));
    };
    Tones t;
    for (int i = 0; i < 7; ++i) {
        const double k = i / 6.0;
        t.edges[Bottom][i] = swatch(k, 1);
        t.edges[Top][i] = swatch(k, 0);
        t.edges[Left][i] = swatch(0, 1 - k);
        t.edges[Right][i] = swatch(1, 1 - k);
    }
    return t;
}
// Paper and ink tints come from the same samples as the rim. Lighten the
// swatches for large type, keeping channel order and neutral covers.
QVector<QColor> Tones::lettering() const {
    QVector<QColor> all;
    for (const auto& e : edges) for (const auto& c : e) all.append(c);
    auto quality = [](const QColor& c) {
        const double hi = std::max({c.redF(), c.greenF(), c.blueF()}), lo = std::min({c.redF(), c.greenF(), c.blueF()});
        return (hi - lo) * 1.45 + hi * 0.5;
    };
    QColor first = all[0], second = all[0];
    for (const auto& c : all) if (quality(c) > quality(first)) first = c;
    auto separation = [&](const QColor& c) { return std::abs(c.redF() - first.redF()) + std::abs(c.greenF() - first.greenF()) + std::abs(c.blueF() - first.blueF()); };
    for (const auto& c : all) if (quality(c) + separation(c) * 0.65 > quality(second) + separation(second) * 0.65) second = c;
    auto ink = [](const QColor& c, double floor) {
        const double r = c.redF(), g = c.greenF(), b = c.blueF(), peak = std::max({r, g, b, 0.06}), luma = (0.2126 * r + 0.7152 * g + 0.0722 * b) / peak;
        const double mix = std::min(1.0, std::max(floor, (0.77 - luma) / std::max(0.01, 1 - luma)));
        auto up = [&](double v) { return std::min(1.0, mix + (1 - mix) * v / peak); };
        return QColor::fromRgbF(up(r), up(g), up(b));
    };
    return {ink(first, 0.17), ink(second, 0.36), ink(first, 0.88)};
}

QImage softened(const QImage& art) {
    const double k = std::min(1.0, 500.0 / std::max(art.width(), art.height()));
    const QImage small = art.convertToFormat(QImage::Format_RGB32).scaled(std::max(1, int(art.width() * k)), std::max(1, int(art.height() * k)), Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    return blurred(small, std::max(4.0, small.height() * 0.075)).convertToFormat(QImage::Format_RGB32);
}
// Browsers can publish covers as small as 60 px. Enlarge those smoothly so they
// read as a soft-focus cover instead of a stamp on black.
QImage enlarged(const QImage& art) {
    const int longest = std::max(art.width(), art.height());
    if (longest <= 0 || longest >= 300) return art;
    const double k = 1000.0 / longest;
    return blurred(art.convertToFormat(QImage::Format_RGB32).scaled(int(art.width() * k), int(art.height() * k), Qt::IgnoreAspectRatio, Qt::SmoothTransformation), k * 0.55).convertToFormat(QImage::Format_RGB32);
}
QImage renderFinish(const QImage& input, const QString& finish) {
    const bool dots = finish == "Halftone", type = finish == "ASCII", weave = finish == "Stitch", scan = finish == "Scanlines";
    if (!dots && !type && !weave && !scan) return {};
    const int cols = dots ? 167 : type ? 144 : scan ? 300 : 112;
    const double aspect = double(input.height()) / input.width();
    const int rows = std::max(1, int(cols * aspect * (type ? 0.63 : 1)));
    const QImage source = input.convertToFormat(QImage::Format_RGB32).scaled(cols, rows, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    QImage out(1800, std::max(1, int(1800 * aspect)), QImage::Format_RGB32);
    out.fill(QColor::fromRgbF(0.016, 0.016, 0.016));
    const double sx = 1800.0 / cols, sy = double(out.height()) / rows;
    QPainter p(&out);
    p.setRenderHint(QPainter::Antialiasing);
    p.setPen(Qt::NoPen);
    const QString ramp = " .:-=+*#%@$";
    QVector<QPainterPath> letters;
    if (type) {
        QFont f = QFontDatabase::systemFont(QFontDatabase::FixedFont);
        f.setPixelSize(100);
        f.setBold(true);
        for (QChar c : ramp) {
            QPainterPath path;
            path.addText(0, 0, f, c);
            letters.append(QTransform::fromScale(sx * 1.65 / 100, sx * 1.65 / 100).map(path));
        }
    }
    for (int row = 0; row < rows; ++row) for (int col = 0; col < cols; ++col) {
        const QColor c = source.pixelColor(col, row);
        const double v = 0.24 * c.redF() + 0.62 * c.greenF() + 0.14 * c.blueF(), x = col * sx, y = row * sy;
        auto gain = [&](double g) { return QColor::fromRgbF(std::min(1.0, c.redF() * g), std::min(1.0, c.greenF() * g), std::min(1.0, c.blueF() * g)); };
        if (dots) {
            const double d = sx * (0.48 + 0.49 * std::sqrt(v));
            p.setBrush(gain(1.25));
            p.drawEllipse(QRectF(x + (sx - d) / 2, y + (sy - d) / 2, d, d));
        } else if (type) {
            p.save();
            p.translate(x, y + sy - sy * 0.13);
            p.fillPath(letters[std::min(int(letters.size()) - 1, int(std::sqrt(v) * letters.size()))], gain(1.75));
            p.restore();
        } else if (weave) {
            p.setPen(QPen(gain(1.45), sx * 0.24, Qt::SolidLine, Qt::RoundCap));
            p.drawLine(QPointF(x + sx * 0.16, y + sy * 0.16), QPointF(x + sx * 0.84, y + sy * 0.84));
            p.drawLine(QPointF(x + sx * 0.16, y + sy * 0.84), QPointF(x + sx * 0.84, y + sy * 0.16));
        } else p.fillRect(QRectF(x, y + sy * 0.22, sx + 0.2, sy * 0.78), gain(1.25));
    }
    return out;
}

static const QImage& dusk() { static const QImage i = QImage(":/assets/Dusk.jpg").convertToFormat(QImage::Format_RGB32); return i; }

Mood::Mood(QSettings* s, QObject* parent) : QObject(parent), store(s) { setArt({}); }
void Mood::setArt(const QImage& art) {
    input = art.isNull() ? dusk() : art.convertToFormat(QImage::Format_RGB32);
    palette = Tones::sample(input);
    cover = std::make_shared<const Pic>(input);
    soft = std::make_shared<const Pic>(softened(input), false);
    draw();
}
void Mood::draw() {
    processed.reset();
    const quint64 mine = ++job;
    ++version;
    emit artChanged();
    emit changed();
    if (m_finish == "Original" || input.width() < 100 || input.height() < 60 || input.height() > input.width() * 2) return;
    QThreadPool::globalInstance()->start([this, mine, image = input, style = m_finish] {
        const QImage out = renderFinish(image, style);
        QMetaObject::invokeMethod(this, [this, mine, out] {
            if (mine != job || out.isNull()) return;
            processed = std::make_shared<const Pic>(out);
            ++version;
            emit artChanged();
        });
    });
}
void Mood::touched(const char* name) { if (!qstrcmp(name, "finish")) draw(); }
Tones Mood::tones() const {
    if (!m_custom) return palette;
    return Tones(QColor::fromHsvF(m_primary, 0.83, 1), QColor::fromHsvF(m_secondary, 0.83, 1));
}
QVariantList Mood::swatches() const {
    QVariantList out;
    const Tones t = tones();
    for (int i = 0; i < 7; ++i) out.append(t.edges[Tones::Left][6 - i]);
    return out;
}
void Mood::reload() {
    store->sync();
    const QString before = m_finish;
    m_waves = store->value("light/waveHeight", 0.26).toDouble();
    m_showWaves = store->value("light/waves", true).toBool();
    m_intensity = store->value("light/glow", 0.82).toDouble();
    m_thickness = store->value("light/width", 3.4).toDouble();
    m_motion = store->value("light/animate", true).toBool();
    m_desktop = store->value("light/desktop", false).toBool();
    m_custom = store->value("light/custom", false).toBool();
    m_primary = store->value("light/first", 0.73).toDouble();
    m_secondary = store->value("light/second", 0.94).toDouble();
    m_finish = store->value("poster/finish", "Original").toString();
    if (before != m_finish) draw(); else emit changed();
}
