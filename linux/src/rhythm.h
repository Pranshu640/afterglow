#pragma once
#include "core/track.h"
#include "sound.h"

// The pulse behind the lights: from the player, tapped, or heard live.
class Rhythm : public QObject {
    Q_OBJECT
    Q_PROPERTY(double bpm READ bpm NOTIFY changed)
    Q_PROPERTY(QString origin READ origin NOTIFY changed)
    Q_PROPERTY(bool live READ live NOTIFY changed)
    Q_PROPERTY(QString status READ status NOTIFY changed)
public:
    Rhythm(Sound* sound, QObject* parent) : QObject(parent), sound(sound) {
        connect(sound, &Sound::tempo, this, [this](double v) { if (m_live && std::abs(v - detected.value_or(0)) >= 2) { detected = v; m_status = "Live levels · tempo estimated locally"; emit changed(); } });
        connect(sound, &Sound::level, this, [this](double v) { if (m_live) emit pulse(v); });
    }
    double bpm() const { return own ? manual : detected ? *detected : fromPlayer.value_or(manual) * rate; }
    QString origin() const { return own ? "Manual" : detected ? "Estimated" : fromPlayer ? "Player" : "Default"; }
    bool live() const { return m_live; }
    QString status() const { return m_status; }
    void match(const Track& t) {
        const double speed = t.playing ? std::max(0.1, t.rate) : rate;
        if (id != t.id()) {
            if (m_live && t.player != player) setLive(false, 0, {});
            id = t.id(); player = t.player;
            detected.reset(); fromPlayer = t.bpm; own = false; manual = 112; taps.clear();
        } else if (t.bpm && fromPlayer != t.bpm) fromPlayer = t.bpm;
        else if (rate == speed) return;
        rate = speed;
        emit changed();
    }
    Q_INVOKABLE void set(double v) { own = true; manual = std::clamp(std::round(v), 45.0, 220.0); emit changed(); }
    Q_INVOKABLE void automatic() { own = false; manual = 112; taps.clear(); emit changed(); }
    Q_INVOKABLE void tap() {
        const double t = wallClock();
        if (!taps.isEmpty() && t - taps.last() > 1.6) taps.clear();
        taps.append(t);
        if (taps.size() > 6) taps.removeFirst();
        if (taps.size() > 1) set(60 * (taps.size() - 1) / (t - taps.first()));
    }
    void setLive(bool on, uint pid, const QStringList& names) {
        if (on) { m_live = sound->listen(pid, names); m_status = m_live ? "Listening for a steady pulse…" : "Couldn’t hear this player. Use Tap tempo."; }
        else { m_live = false; m_status.clear(); detected.reset(); sound->stopListening(); }
        emit changed();
    }
signals:
    void changed();
    void pulse(double strength);
private:
    Sound* sound;
    double manual = 112, rate = 1;
    std::optional<double> fromPlayer, detected;
    bool own = false, m_live = false;
    QString id, player, m_status;
    QVector<double> taps;
};
