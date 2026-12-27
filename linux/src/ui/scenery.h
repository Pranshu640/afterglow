#pragma once
#include "../mood.h"
#include "spring.h"
#include <QTimer>

// Light that runs around the edge of the window in the colors of the cover.
class Halo : public CanvasItem {
    Q_OBJECT
    Q_PROPERTY(bool small MEMBER small)
    Q_PROPERTY(double radius MEMBER radius)
public:
    explicit Halo(QQuickItem* parent = nullptr);
protected:
    bool paint(Canvas& c, double now) override;
private:
    void ring(Canvas& c, double strength, double thick, double alive) const;
    Tones shown, goal, from;
    double changed = -10, phase = 0, beat = 0, before = 0, radius = 0;
    Spring loud{0}, awake{0};
    bool small = false, ready = false;
    double heard = -10;
};

// The cover, filling the space with mirrored sides, over its own colors.
class ArtField : public CanvasItem {
    Q_OBJECT
    Q_PROPERTY(QString look MEMBER look WRITE setLook)
    Q_PROPERTY(double radius MEMBER radius)
public:
    explicit ArtField(QQuickItem* parent = nullptr);
    void setLook(const QString& l) { look = l; update(); }
protected:
    bool paint(Canvas& c, double now) override;
private:
    void field(Canvas& c, const PicRef& art, const PicRef& blur, double alpha, bool expanded) const;
    QString look = "field";      // field, blur
    double radius = 0;
    PicRef art, blur, oldArt, oldBlur;
    double changed = -10;
};

// The cover as an object: rounded corners, a hairline and a soft shadow.
class Sleeve : public CanvasItem {
    Q_OBJECT
    Q_PROPERTY(bool plain MEMBER plain)
    Q_PROPERTY(bool square MEMBER square)
    Q_PROPERTY(double radius MEMBER radius)
public:
    explicit Sleeve(QQuickItem* parent = nullptr);
protected:
    bool paint(Canvas& c, double now) override;
private:
    bool plain = false, square = false;
    double radius = -1;
    PicRef art, old;
    double changed = -10;
};
