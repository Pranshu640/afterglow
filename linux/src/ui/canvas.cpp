#include "canvas.h"
#include <QHash>
#include <QQuickWindow>
#include <QSGGeometryNode>
#include <QSGMaterial>
#include <QSGTexture>
#include <QScreen>
#include <chrono>
#include <cmath>

// MARK: Material: a picture times a color per corner

class InkMaterial : public QSGMaterial {
public:
    InkMaterial() { setFlag(Blending); }
    QSGTexture* texture = nullptr;
    QSGMaterialType* type() const override { static QSGMaterialType t; return &t; }
    QSGMaterialShader* createShader(QSGRendererInterface::RenderMode) const override;
    int compare(const QSGMaterial* o) const override {
        const auto a = texture ? texture->comparisonKey() : 0, b = static_cast<const InkMaterial*>(o)->texture ? static_cast<const InkMaterial*>(o)->texture->comparisonKey() : 0;
        return a < b ? -1 : a > b;
    }
};
class InkShader : public QSGMaterialShader {
public:
    InkShader() {
        setShaderFileName(VertexStage, ":/shaders/ink.vert.qsb");
        setShaderFileName(FragmentStage, ":/shaders/ink.frag.qsb");
    }
    bool updateUniformData(RenderState& state, QSGMaterial*, QSGMaterial*) override {
        QByteArray* buf = state.uniformData();
        if (state.isMatrixDirty()) memcpy(buf->data(), state.combinedMatrix().constData(), 64);
        if (state.isOpacityDirty()) { const float o = state.opacity(); memcpy(buf->data() + 64, &o, 4); }
        return true;
    }
    void updateSampledImage(RenderState& state, int, QSGTexture** texture, QSGMaterial* now, QSGMaterial*) override {
        QSGTexture* t = static_cast<InkMaterial*>(now)->texture;
        if (t) t->commitTextureOperations(state.rhi(), state.resourceUpdateBatch());
        *texture = t;
    }
};
QSGMaterialShader* InkMaterial::createShader(QSGRendererInterface::RenderMode) const { return new InkShader; }

static const QSGGeometry::AttributeSet& layout() {
    static QSGGeometry::Attribute list[] = {
        QSGGeometry::Attribute::createWithAttributeType(0, 2, QSGGeometry::FloatType, QSGGeometry::PositionAttribute),
        QSGGeometry::Attribute::createWithAttributeType(1, 2, QSGGeometry::FloatType, QSGGeometry::TexCoordAttribute),
        QSGGeometry::Attribute::createWithAttributeType(2, 4, QSGGeometry::FloatType, QSGGeometry::ColorAttribute)};
    static QSGGeometry::AttributeSet set{3, sizeof(Canvas::Vertex), list};
    return set;
}
class CanvasNode : public QSGNode {
public:
    struct Shelf { std::unique_ptr<QSGTexture> texture; int idle = 0; };
    QHash<quint64, std::shared_ptr<Shelf>> shelf;
    std::vector<QSGGeometryNode*> nodes;
    void show(const Canvas& canvas, QQuickWindow* window) {
        for (auto& s : shelf) ++s->idle;
        size_t n = 0;
        for (const auto& b : canvas.batches) {
            if (b.order.empty()) continue;
            if (n == nodes.size()) {
                auto* node = new QSGGeometryNode;
                auto* g = new QSGGeometry(layout(), 0, 0, QSGGeometry::UnsignedShortType);
                g->setDrawingMode(QSGGeometry::DrawTriangles);
                g->setVertexDataPattern(QSGGeometry::StreamPattern);
                g->setIndexDataPattern(QSGGeometry::StreamPattern);
                node->setGeometry(g);
                node->setMaterial(new InkMaterial);
                node->setFlags(OwnsGeometry | OwnsMaterial | OwnedByParent);
                appendChildNode(node);
                nodes.push_back(node);
            }
            QSGGeometryNode* node = nodes[n++];
            QSGGeometry* g = node->geometry();
            g->allocate(int(b.points.size()), int(b.order.size()));
            memcpy(g->vertexData(), b.points.data(), b.points.size() * sizeof(Canvas::Vertex));
            memcpy(g->indexData(), b.order.data(), b.order.size() * sizeof(quint16));
            auto& s = shelf[b.pic->id];
            if (!s) {
                s = std::make_shared<Shelf>();
                s->texture.reset(window->createTextureFromImage(b.pic->image, b.pic->mipmap ? QQuickWindow::TextureHasMipmaps : QQuickWindow::CreateTextureOptions()));
                s->texture->setFiltering(QSGTexture::Linear);
                if (b.pic->mipmap) s->texture->setMipmapFiltering(QSGTexture::Linear);
                s->texture->setHorizontalWrapMode(QSGTexture::ClampToEdge);
                s->texture->setVerticalWrapMode(QSGTexture::ClampToEdge);
            }
            s->idle = 0;
            static_cast<InkMaterial*>(node->material())->texture = s->texture.get();
            node->markDirty(DirtyGeometry | DirtyMaterial);
        }
        while (nodes.size() > n) { removeChildNode(nodes.back()); delete nodes.back(); nodes.pop_back(); }
        for (auto it = shelf.begin(); it != shelf.end();) it = it.value()->idle > 90 || (it.value()->idle > 2 && shelf.size() > 80) ? shelf.erase(it) : std::next(it);
    }
};

// MARK: Shapes

PicRef Canvas::white() {
    static const PicRef pic = [] { QImage i(4, 4, QImage::Format_ARGB32_Premultiplied); i.fill(Qt::white); return std::make_shared<const Pic>(i, false); }();
    return pic;
}
PicRef Canvas::glow() {
    static const PicRef pic = [] {
        const int n = 64;
        QImage i(n, n, QImage::Format_ARGB32_Premultiplied);
        for (int y = 0; y < n; ++y) for (int x = 0; x < n; ++x) {
            const double d = std::min(1.0, std::hypot(x - 31.5, y - 31.5) / 31.5), v = std::exp(-d * d * 4.2) * (1 - d * d * d);
            const int a = int(255 * std::max(0.0, v));
            i.setPixel(x, y, qRgba(a, a, a, a));
        }
        return std::make_shared<const Pic>(i, true);
    }();
    return pic;
}
Canvas::Batch& Canvas::batch(const PicRef& pic, size_t points) {
    if (batches.empty() || batches.back().pic != pic || batches.back().points.size() + points > 60000) batches.push_back({pic, {}, {}});
    return batches.back();
}
void Canvas::quad(const PicRef& pic, const QPointF p[4], const QRectF& uv, const Ink c[4]) {
    Batch& b = batch(pic, 4);
    const quint16 n = quint16(b.points.size());
    for (int i = 0; i < 4; ++i) {
        const QPointF q = base.map(p[i]);
        b.points.push_back({float(q.x()), float(q.y()), float(i % 2 ? uv.right() : uv.left()), float(i > 1 ? uv.bottom() : uv.top()), c[i].r, c[i].g, c[i].b, c[i].a});
    }
    for (int i : {0, 1, 2, 2, 1, 3}) b.order.push_back(quint16(n + i));
}
void Canvas::triangles(const PicRef& pic, const std::vector<Vertex>& points, const std::vector<int>& order) {
    Batch& b = batch(pic ? pic : white(), points.size());
    const int n = int(b.points.size());
    for (Vertex v : points) { const QPointF q = base.map(QPointF(v.x, v.y)); v.x = float(q.x()); v.y = float(q.y()); b.points.push_back(v); }
    for (int i : order) b.order.push_back(quint16(n + i));
}
void Canvas::image(const PicRef& pic, const QRectF& r, const Ink& c, const QRectF& uv) {
    const QPointF p[4] = {r.topLeft(), r.topRight(), r.bottomLeft(), r.bottomRight()};
    const Ink all[4] = {c, c, c, c};
    quad(pic, p, uv, all);
}
void Canvas::rect(const QRectF& r, const Ink& c) { image(white(), r, c); }
void Canvas::gradient(const QRectF& r, const Ink& tl, const Ink& tr, const Ink& bl, const Ink& br) {
    const QPointF p[4] = {r.topLeft(), r.topRight(), r.bottomLeft(), r.bottomRight()};
    const Ink all[4] = {tl, tr, bl, br};
    quad(white(), p, {0, 0, 1, 1}, all);
}
static std::vector<QPointF> contour(const QRectF& r, const double radius[4]) {
    std::vector<QPointF> out;
    const QPointF centers[4] = {{r.left() + radius[0], r.top() + radius[0]}, {r.right() - radius[1], r.top() + radius[1]}, {r.right() - radius[2], r.bottom() - radius[2]}, {r.left() + radius[3], r.bottom() - radius[3]}};
    for (int c = 0; c < 4; ++c) {
        const int steps = std::max(2, std::min(24, int(radius[c] * 0.9)));
        for (int i = 0; i <= steps; ++i) {
            const double a = M_PI * (1 + c * 0.5 + 0.5 * i / steps);
            out.push_back(centers[c] + QPointF(std::cos(a), std::sin(a)) * radius[c]);
        }
    }
    return out;
}
void Canvas::round(const QRectF& r, const double radius[4], const Ink& c, const PicRef& pic, const QRectF& uv) {
    if (r.width() <= 1 || r.height() <= 1) return;
    // The last pixel fades out, which gives clean edges without multisampling.
    const double px = 1 / ratio;
    double inner[4], outer[4];
    const double most = std::min(r.width(), r.height()) / 2;
    for (int i = 0; i < 4; ++i) { outer[i] = std::min(most, radius[i]) + px / 2; inner[i] = std::max(0.0, outer[i] - px); }
    const QRectF big = r.adjusted(-px / 2, -px / 2, px / 2, px / 2), small = r.adjusted(px / 2, px / 2, -px / 2, -px / 2);
    double same[4];
    for (int i = 0; i < 4; ++i) same[i] = std::max(outer[i], 1.0);
    auto a = contour(small, inner), b = contour(big, same);
    if (a.size() != b.size()) { for (int i = 0; i < 4; ++i) inner[i] = same[i]; a = contour(small, inner); }
    const int n = int(std::min(a.size(), b.size()));
    std::vector<Vertex> points;
    std::vector<int> order;
    auto add = [&](const QPointF& p, const Ink& i) {
        points.push_back({float(p.x()), float(p.y()), float(uv.left() + uv.width() * (p.x() - r.left()) / r.width()), float(uv.top() + uv.height() * (p.y() - r.top()) / r.height()), i.r, i.g, i.b, i.a});
    };
    add(r.center(), c);
    for (int i = 0; i < n; ++i) { add(a[i], c); add(b[i], c.faded(0)); }
    for (int i = 0; i < n; ++i) {
        const int j = (i + 1) % n;
        for (int v : {0, 1 + 2 * i, 1 + 2 * j, 1 + 2 * i, 2 + 2 * i, 1 + 2 * j, 1 + 2 * j, 2 + 2 * i, 2 + 2 * j}) order.push_back(v);
    }
    triangles(pic, points, order);
}
void Canvas::round(const QRectF& r, double radius, const Ink& c, const PicRef& pic, const QRectF& uv) {
    const double all[4] = {radius, radius, radius, radius};
    round(r, all, c, pic, uv);
}
void Canvas::outline(const QRectF& r, double radius, double width, const Ink& c) {
    const double all[4] = {radius, radius, radius, radius}, px = 1 / ratio;
    const auto line = contour(r, all);
    const QPointF middle = r.center();
    std::vector<Vertex> points;
    std::vector<int> order;
    const int n = int(line.size());
    for (int i = 0; i < n; ++i) {
        const QPointF before = line[(i + n - 1) % n], after = line[(i + 1) % n];
        QPointF t = after - before;
        const double len = std::max(1e-6, std::hypot(t.x(), t.y()));
        const QPointF in(-t.y() / len, t.x() / len);
        const double places[4] = {-px / 2, px / 2, width - px / 2, width + px / 2};
        for (int k = 0; k < 4; ++k) {
            const QPointF p = line[i] + in * places[k];
            const Ink ink = k == 1 || k == 2 ? c : c.faded(0);
            points.push_back({float(p.x()), float(p.y()), 0.5f, 0.5f, ink.r, ink.g, ink.b, ink.a});
        }
        const int a = i * 4, b = (i + 1) % n * 4;
        for (int k = 0; k < 3; ++k) for (int v : {a + k, a + k + 1, b + k, b + k, a + k + 1, b + k + 1}) order.push_back(v);
    }
    Q_UNUSED(middle);
    triangles({}, points, order);
}

// MARK: Time

double FrameClock::fixed = -1;
static double steady() {
    return std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count();
}
double FrameClock::now() { return fixed >= 0 ? fixed : steady(); }
double FrameClock::tick(QQuickWindow* window) {
    if (fixed >= 0) return fixed;
    struct State { double shown = 0, real = 0; };
    static QHash<QQuickWindow*, State> all;     // only touched while the GUI thread waits
    State& s = all[window];
    const double real = steady();
    // Items of the same frame share one moment.
    if (real - s.real < 0.0015 && s.shown > 0) return s.shown;
    const double refresh = window->screen() ? window->screen()->refreshRate() : 60, step = 1 / std::max(24.0, refresh), gap = real - s.shown;
    if (gap > 0.1 || gap < 0.55 * step) s.shown = std::max(s.shown, real);
    else {
        const double next = s.shown + std::round(gap / step) * step;
        s.shown = next + (real - next) * 0.08;
    }
    s.real = real;
    return s.shown;
}

// MARK: Item

CanvasItem::CanvasItem(QQuickItem* parent) : QQuickItem(parent) { setFlag(ItemHasContents); }
void CanvasItem::itemChange(ItemChange change, const ItemChangeData& data) {
    QQuickItem::itemChange(change, data);
    if (change == ItemVisibleHasChanged || change == ItemSceneChange || change == ItemDevicePixelRatioHasChanged) update();
}
void CanvasItem::geometryChange(const QRectF& now, const QRectF& before) {
    QQuickItem::geometryChange(now, before);
    update();
}
QSGNode* CanvasItem::updatePaintNode(QSGNode* old, UpdatePaintNodeData*) {
    auto* node = static_cast<CanvasNode*>(old);
    if (!node) node = new CanvasNode;
    Canvas canvas;
    canvas.ratio = window()->effectiveDevicePixelRatio();
    bool more = false;
    if (width() > 0 && height() > 0) more = paint(canvas, FrameClock::tick(window()));
    node->show(canvas, window());
    if (more) QMetaObject::invokeMethod(this, [this] { update(); }, Qt::QueuedConnection);
    return node;
}
