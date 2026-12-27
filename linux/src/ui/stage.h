#pragma once
#include "../core/score.h"
#include "spring.h"
#include "wordart.h"
#include <QTimer>
#include <map>

struct Scene {
    const Score* score;
    int i;                      // the word being sung
    double w, h;
    QVector<QColor> inks;
    bool reduced;
    double speed;               // 0 while paused
    double late;                // how long ago the word started, at most one frame or two
    double unit() const { return std::min(w / 1050, h / 520); }
    const WordCue& current() const { return score->words[i]; }
    Range sky() const { const int a = i / 13 * 13; return {a, std::min(a + 13, int(score->words.size()))}; }
    QPointF star(int k) const;
};

// Easing with the control points of a cubic curve.
double curve(double x1, double y1, double x2, double y2, double t);

// How a word sits on the stage.
struct Pose { double x = 0, y = 0, wide = 1, tall = 1, lean = 0, turn = 0, alpha = 1, focus = 1, z = 0; };

// One word: a sharp picture over a soft one, moved by springs.
struct Actor {
    ArtRef art;
    Spring part[8];
    double z = 0;
    QColor from, to;
    double tinted = -10;
    // Rush only: past the camera, handing over to its own streak.
    bool flying = false;
    Pose begin, end;
    double left = 0, length = 0.2;
    void set(const Pose& p);
    void go(const Pose& p, double rate, double now, double delay = 0);
    Pose pose(double now) const;
    void tint(const QColor& c, double now);
    double rests(double now) const;
};

// Bloom, Rush, Fisheye, Poster and Video share one stage. Each word keeps a
// single picture from the moment it appears until it leaves.
class Flight {
public:
    void update(const Scene& s, const QString& mode, double now, double scale);
    bool draw(Canvas& c, double now);
    void clear() { cast.clear(); leaving.clear(); prior = -1; count = -1; }
private:
    struct Shape { bool caps; double widest; int tallest; };
    Shape shape() const;
    double size(const Scene& s, int r) const;
    int page(int r) const { return rows.pageOf[rows.rows[r].words.from]; }
    WordSpec spec(const Scene& s, int k) const;
    QColor ink(const Scene& s, int k, bool hot) const;
    Range visible(const Scene& s) const;
    Pose pose(const Scene& s, int k) const;
    Pose place(const Scene& s, int k) const;
    Pose entrance(Pose goal, const Scene& s, int k) const;
    void exit(Actor a, int k, const Scene& s, double rate, double now);
    std::map<int, Actor> cast;
    std::vector<Actor> leaving;
    Rows rows;
    QString mode;
    int prior = -1, count = -1;
    double w = 0, h = 0, density = 0;
    bool reduced = false, moving = false;
    QVector<QColor> inks;
    Spring sway{0};
    double swayed = -1, phase = 0;
};

class Constellation {
public:
    void update(const Scene& s, double now, double scale);
    bool draw(Canvas& c, double now);
    void clear() { nodes.clear(); fading.clear(); region = -1; }
private:
    struct Node { ArtRef art; QPointF at, before; Spring x, y, size, alpha, star, glow, edge; bool joined = false; double unit = 1; };
    void paint(Canvas& c, const Node& n, double now, double fade) const;
    std::vector<Node> nodes, fading;
    double fadeStart = 0;
    int region = -1, active = -1;
    double w = 0, h = 0, unit = 1;
    QColor tone;
    double until = 0;
};

class Messages {
public:
    void update(const Scene& s, double now, double scale);
    bool draw(Canvas& c, double now);
    void clear() { bubbles.clear(); line = -1; }
    int hit(QPointF p, double now) const;
private:
    struct Bit { ArtRef art; double x, y; int k; Spring said, grown; };
    struct Bubble { int line; double wide, tall; bool right; std::vector<Bit> bits; Spring y, alpha, scale; };
    Bubble make(const Scene& s, int n, double scale) const;
    std::vector<Bubble> bubbles;
    int line = -1, active = -1;
    double w = 0, h = 0, unit = 1;
    QColor accent;
    double until = 0;
};

// Three passes of tapered streaks for Rush.
class Trails {
public:
    void draw(Canvas& c, double w, double h, double phase, double alpha) const;
};

class LyricStage : public CanvasItem {
    Q_OBJECT
    Q_PROPERTY(QString mode READ mode WRITE setMode NOTIFY modeChanged)
    Q_PROPERTY(bool overlay MEMBER overlay)
public:
    explicit LyricStage(QQuickItem* parent = nullptr);
    QString mode() const { return m_mode; }
    void setMode(const QString& m);
    Q_INVOKABLE void tap(double x, double y);
signals:
    void modeChanged();
protected:
    bool paint(Canvas& c, double now) override;
private:
    QString m_mode = "Bloom";
    bool overlay = false;
    Flight flight;
    Constellation sky;
    Messages chat;
    Trails trails;
    quint64 version = ~0ull;
    int active = -1;
    double trailPhase = 0, before = 0;
    Spring streaks{0};
    QTimer wake;
};
