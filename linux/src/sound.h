#pragma once
#include "core/follow.h"
#include <QObject>
#include <QVariant>
#include <mutex>

struct pa_threaded_mainloop;
struct pa_context;
struct pa_stream;

// The sound server: output volume, output devices, and what one player plays.
// PipeWire answers the same calls as PulseAudio.
class Sound : public QObject {
    Q_OBJECT
    Q_PROPERTY(double volume READ volume NOTIFY changed)
    Q_PROPERTY(bool muted READ muted NOTIFY changed)
    Q_PROPERTY(bool available READ available NOTIFY changed)
    Q_PROPERTY(QString name READ name NOTIFY changed)
    Q_PROPERTY(QVariantList devices READ devices NOTIFY changed)
public:
    explicit Sound(QObject* parent = nullptr);
    ~Sound() override;
    void start();
    double volume() const { return m_volume; }
    bool muted() const { return m_muted; }
    bool available() const { return m_available; }
    QString name() const { return m_name; }
    QVariantList devices() const { return m_devices; }
    double latency() const { return m_latency; }
    Q_INVOKABLE void change(double volume);
    Q_INVOKABLE void mute(bool on);
    Q_INVOKABLE void select(const QString& device);

    // Hear one player and nothing else. No microphone, nothing is stored.
    struct Clip { std::vector<float> samples; double start = 0, rate = 16000, silence = 0; };
    bool listen(uint pid, const QStringList& names);
    void stopListening();
    bool listening() const { return stream != nullptr; }
    Clip recent(double since);
signals:
    void changed();
    void level(double strength);                    // ten times a second
    void tempo(double bpm);
public:                                             // called by the sound server's thread
    void refresh();
    void state();
    void heard();
private:
    pa_threaded_mainloop* loop = nullptr;
    pa_context* context = nullptr;
    pa_stream* stream = nullptr;
    double m_volume = 0, m_latency = 0;
    bool m_muted = false, m_available = false;
    QString m_name, m_sink;
    int channels = 2;
    QVariantList m_devices;
    std::mutex lock;
    std::vector<float> ring;
    double clock = 0, quiet = 0;
    TempoMeter meter;
    double sum = 0, peak = 0;
    int samples = 0, blocks = 0;
};
