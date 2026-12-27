#pragma once
#include <QColor>
#include <QImage>
#include <QQuickItem>
#include <memory>

// A picture that can be drawn. The texture is made on the render thread the
// first time it is needed, and dropped when it hasn't been used for a while.
struct Pic {
    explicit Pic(QImage image, bool smooth = true) : image(std::move(image)), mipmap(smooth), id(++last) {}
    const QImage image;
    const bool mipmap;
    const quint64 id;
    double width() const { return image.width(); }
    double height() const { return image.height(); }
    static inline std::atomic<quint64> last{0};
};
using PicRef = std::shared_ptr<const Pic>;

// Premultiplied color for one corner.
struct Ink {
    float r = 1, g = 1, b = 1, a = 1;
    Ink() = default;
    Ink(const QColor& c, double alpha = 1) { a = float(c.alphaF() * alpha); r = c.redF() * a; g = c.greenF() * a; b = c.blueF() * a; }
    static Ink white(double alpha) { Ink i; i.r = i.g = i.b = i.a = float(alpha); return i; }
    static Ink black(double alpha) { Ink i; i.r = i.g = i.b = 0; i.a = float(alpha); return i; }
    Ink faded(double k) const { Ink i = *this; i.r *= k; i.g *= k; i.b *= k; i.a *= k; return i; }
};

// Collects the triangles of one frame.
class Canvas {
public:
    struct Vertex { float x, y, u, v, r, g, b, a; };
    struct Batch { PicRef pic; std::vector<Vertex> points; std::vector<quint16> order; };
    std::vector<Batch> batches;
    double ratio = 1;                      // device pixels per unit
    QTransform base;                       // applied to every point

    // Corners in the order top left, top right, bottom left, bottom right.
    void quad(const PicRef& pic, const QPointF p[4], const QRectF& uv, const Ink c[4]);
    void rect(const QRectF& r, const Ink& c);
    void gradient(const QRectF& r, const Ink& tl, const Ink& tr, const Ink& bl, const Ink& br);
    void image(const PicRef& pic, const QRectF& to, const Ink& c, const QRectF& uv = {0, 0, 1, 1});
    // Fill a shape with rounded corners. Radii: top left, top right, bottom right, bottom left.
    void round(const QRectF& r, const double radius[4], const Ink& c, const PicRef& pic = {}, const QRectF& uv = {0, 0, 1, 1});
    void round(const QRectF& r, double radius, const Ink& c, const PicRef& pic = {}, const QRectF& uv = {0, 0, 1, 1});
    void outline(const QRectF& r, double radius, double width, const Ink& c);
    void triangles(const PicRef& pic, const std::vector<Vertex>& points, const std::vector<int>& order);
    static PicRef white();
    static PicRef glow();                  // a soft round light
private:
    Batch& batch(const PicRef& pic, size_t points);
};

// The clock every animation reads. Frames reach the screen at even intervals
// while the program is woken at uneven ones, so the time is snapped to the
// refresh of the display. That is the difference between smooth and almost smooth.
class FrameClock {
public:
    static double now();                   // seconds, steady
    static double tick(QQuickWindow* window);
    static double fixed;                   // when set, a recording moves the clock by hand
};

class CanvasItem : public QQuickItem {
    Q_OBJECT
public:
    explicit CanvasItem(QQuickItem* parent = nullptr);
protected:
    // Draw the frame for this moment. Return true while something still moves.
    virtual bool paint(Canvas& canvas, double now) = 0;
    QSGNode* updatePaintNode(QSGNode* old, UpdatePaintNodeData*) override;
    void itemChange(ItemChange change, const ItemChangeData& data) override;
    void geometryChange(const QRectF& now, const QRectF& before) override;
};
