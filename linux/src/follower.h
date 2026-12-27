#pragma once
#include "core/follow.h"
#include "sound.h"
#include <QObject>
#include <QSettings>
#include <QTimer>

// Keeps the lyrics with the singer. Every few seconds it matches the words it
// heard to the lyrics and moves them to where they were really sung. What it
// learns is kept, so the next play is right from the first line.
class Follower : public QObject {
    Q_OBJECT
public:
    Follower(Sound* sound, QSettings* store, QObject* parent) : QObject(parent), sound(sound), store(store) {}
    static bool supported() { return false; }
    bool locked() const { return m_locked; }
    bool enabled() const { return false; }
    void setEnabled(bool) {}
    QString status() const { return m_status; }
    Lines load(const Lines& lines, const Track& track, uint, const QStringList&) { return WordTimes::retimed(lines, track.duration); }
    void clock(const Track&, bool) {}
    void forget() {}
signals:
    void found(const Lines& lines, bool first);
    void changed();
private:
    Sound* sound;
    QSettings* store;
    bool m_locked = false;
    QString m_status;
};
