#pragma once
#include "ui/canvas.h"
#include <QObject>
#include <QSettings>
#include <array>

// Seven colors along each edge of the cover. Bottom and top run left to right,
// left and right run from the bottom up.
struct Tones {
    enum Edge { Bottom, Top, Left, Right };
    std::array<std::array<QColor, 7>, 4> edges;
    Tones();
    Tones(const QColor& a, const QColor& b);
    static Tones sample(const QImage& art);
    QVector<QColor> lettering() const;
};
QImage renderFinish(const QImage& input, const QString& finish);
QVector<uchar> coverGrid(const QImage& image);       // a 12 by 12 thumbnail
QImage softened(const QImage& art);
QImage enlarged(const QImage& art);
QColor blend(const QColor& a, const QColor& b, double t);

#define SETTING(type, name, key, fallback) \
    Q_PROPERTY(type name READ name WRITE set_##name NOTIFY changed) \
public: \
    type name() const { return m_##name; } \
    void set_##name(type v) { if (m_##name == v) return; m_##name = v; store->setValue(key, v); touched(#name); emit changed(); } \
private: \
    type m_##name = store->value(key, fallback).value<type>();

// Everything about the look: colors, lighting and the poster behind the words.
class Mood : public QObject {
    Q_OBJECT
    QSettings* store;
    SETTING(double, waves, "light/waveHeight", 0.26)
    SETTING(bool, showWaves, "light/waves", true)
    SETTING(double, intensity, "light/glow", 0.82)
    SETTING(double, thickness, "light/width", 3.4)
    SETTING(bool, motion, "light/animate", true)
    SETTING(bool, desktop, "light/desktop", false)
    SETTING(bool, custom, "light/custom", false)
    SETTING(double, primary, "light/first", 0.73)
    SETTING(double, secondary, "light/second", 0.94)
    SETTING(bool, poster, "poster/show", true)
    SETTING(double, shade, "poster/dim", 0.43)
    SETTING(QString, finish, "poster/finish", "Original")
    SETTING(bool, reduced, "motion/reduce", false)
    Q_PROPERTY(QVariantList swatches READ swatches NOTIFY changed)
    Q_PROPERTY(double aspect READ aspect NOTIFY artChanged)
    Q_PROPERTY(bool tiny READ tiny NOTIFY artChanged)
public:
    Mood(QSettings* store, QObject* parent);
    void setArt(const QImage& art);                  // null shows the default cover
    void reload();                                   // another window changed something
    Tones tones() const;
    PicRef art() const { return processed ? processed : cover; }
    PicRef plainCover() const { return cover; }
    PicRef blur() const { return soft; }
    QVariantList swatches() const;
    double aspect() const { return cover->height() > 0 ? cover->width() / cover->height() : 1; }
    bool tiny() const { return std::max(cover->width(), cover->height()) < 150; }
    quint64 version = 0;
signals:
    void changed();
    void artChanged();
private:
    void touched(const char* name);
    void draw();
    QImage input;
    Tones palette;
    PicRef cover, processed, soft;
    quint64 job = 0;
};
#undef SETTING
