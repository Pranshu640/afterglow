#pragma once
#include "canvas.h"

// How one word is drawn. Equal specs share one picture. Words are drawn in
// white and take their color on the way to the screen.
struct WordSpec {
    enum Face { Heavy, HeavyItalic, Serif, Medium, SemiBold };
    QString text;
    double size;
    double scale = 1;
    double maxWidth = 100000;
    Face face = Heavy;
    bool bulge = false, smear = false;
    // Where the word starts and ends in its row, from -1 to 1. The lens spans the row.
    double lo = -1, hi = 1;
    QString key() const;
};

// A word, typeset once. The box is centered on the capitals, so every word
// shares a baseline and a size whatever letters it has.
struct WordArt {
    PicRef image, soft, smear;
    QSizeF size, softSize, smearSize;
    double ink = 0, cap = 0, em = 0, advance = 0;
    double origin = 0;          // from the start of the word to the middle of the box
    qsizetype bytes = 0;
    bool colored = false;       // an emoji keeps its own colors

    static std::shared_ptr<const WordArt> make(const WordSpec& spec);
    static std::shared_ptr<const WordArt> get(const WordSpec& spec);
    // Words are drawn ahead of time on other threads. Drawing one as it is
    // sung would hold up the very frame that starts its move.
    static void warm(const QVector<WordSpec>& specs);
    static QFont font(WordSpec::Face face, double size);
    static double width(const QString& text);       // in ems, heavy
    static double advanceOf(const QString& text, WordSpec::Face face, double size);
    // Where a point of a row lands under the lens. Both run from -1 to 1.
    static double bend(double x) { return x * (1 + 0.09 * (1 - x * x)); }
    void draw(Canvas& c, const QTransform& t, const Ink& ink, double sharp, double haze) const;
};
using ArtRef = std::shared_ptr<const WordArt>;
QImage blurred(const QImage& source, double sigma);
void loadFonts();
