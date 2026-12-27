#pragma once
#include "../core/track.h"
#include "spring.h"
#include "wordart.h"
#include <QTimer>

// Every line of the song next to the cover. Each word fills and lifts as it is sung.
class FlowView : public CanvasItem {
    Q_OBJECT
    Q_PROPERTY(double unit READ unit WRITE setUnit NOTIFY unitChanged)
    Q_PROPERTY(bool scrolling READ scrolling NOTIFY scrollingChanged)
public:
    explicit FlowView(QQuickItem* parent = nullptr);
    double unit() const { return m_unit; }
    void setUnit(double u) { if (u == m_unit) return; m_unit = u; laid = false; emit unitChanged(); update(); }
    bool scrolling() const { return m_scrolling; }
    Q_INVOKABLE void follow();
signals:
    void unitChanged();
    void scrollingChanged();
protected:
    bool paint(Canvas& c, double now) override;
    void wheelEvent(QWheelEvent* e) override;
    void hoverMoveEvent(QHoverEvent* e) override;
    void hoverLeaveEvent(QHoverEvent* e) override;
    void mousePressEvent(QMouseEvent* e) override;
    void mouseMoveEvent(QMouseEvent* e) override;
    void mouseReleaseEvent(QMouseEvent* e) override;
    void geometryChange(const QRectF& now, const QRectF& before) override;
private:
    struct Bit { QString text; double x, y, wide, a, b; };       // a and b: where it is in the line, 0 to 1
    struct Row { QVector<Bit> bits; double y = 0, tall = 0; Spring size{0}, light{0.4}; };
    void layout();
    int at(double y) const;
    void scrollBy(double d);
    void touch();
    QVector<Row> rows;
    bool laid = false, m_scrolling = false, fresh = true, dragging = false, dragged = false;
    double m_unit = 1, em = 32, total = 0, density = 1, dragY = 0;
    int active = -1, hover = -1;
    quint64 version = ~0ull;
    Spring scroll{0};
    QTimer resume, wake;
};
