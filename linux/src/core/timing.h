#pragma once
#include "track.h"
#include <QCryptographicHash>
#include <QSettings>
#include <algorithm>

// Positive values bring the lyric forward. Store whole tenths so nudges cancel exactly.
class LyricTiming {
public:
    explicit LyricTiming(QSettings* store) : store(store) {}
    int steps = 0;
    // Corrections made by ear for the published times don't apply once a song is matched to the singer.
    bool heard = false;
    double seconds() const { return steps / 10.0; }
    QString label() const {
        if (!steps) return "Original timing";
        return QString::asprintf("%.1f s %s", std::abs(seconds()), steps > 0 ? "earlier" : "later");
    }
    void select(const Track& track, bool matched = false) {
        heard = matched;
        key.clear();
        steps = 0;
        // A video and a studio release can have different intros. Include the
        // source and avoid using album or elapsed time, which can change during playback.
        if (!track.present() || track.title.isEmpty()) return;
        const auto digest = QCryptographicHash::hash(track.id().normalized(QString::NormalizationForm_C).toUtf8(), QCryptographicHash::Sha256).toHex();
        key = (heard ? "heard/" : "timing/") + digest;
        steps = std::clamp(store->value(key, 0).toInt(), -100, 100);
    }
    void adjust(int by) {
        steps = std::clamp(steps + by, -100, 100);
        if (key.isEmpty()) return;
        if (steps) store->setValue(key, steps); else store->remove(key);
    }
    void reset() { adjust(-steps); }
private:
    QSettings* store;
    QString key;
};
